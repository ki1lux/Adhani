import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:myadhan/controller/LocationController.dart';
import 'package:myadhan/model/PrayerTimeModel.dart';
import 'package:myadhan/services/app_exception.dart';
import 'package:myadhan/services/app_logger.dart';
import 'package:myadhan/services/prayer_calculator.dart';
import 'package:myadhan/services/prayer_offsets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Provider for the location controller
final locationControllerProvider = Provider<LocationController>((ref) {
  return LocationController();
});

final prayerCalculatorProvider = Provider<PrayerCalculator>((ref) {
  return const PrayerCalculator();
});

/// Prayer times, computed on-device.
///
/// There is no network call anywhere in this notifier. Times come from
/// [PrayerCalculator], which is a pure function of (coordinates, date,
/// method) — so the only thing that can fail is finding out where the user is,
/// and the only thing that can be "stale" is the clock.
///
/// This replaced an HTTP client, a month-long on-disk cache, a connectivity
/// listener, a retry ladder and an offline banner. All of that existed to
/// paper over the app not being able to answer its own central question
/// without a server. It can now, so none of it is needed.
class PrayerTimesNotifier extends StateNotifier<AsyncValue<PrayerTimeModel>> {
  final LocationController _locationController;
  final PrayerCalculator _calculator;

  Timer? _boundaryTimer;

  /// Remembered so an automatic refresh targets the place the user chose
  /// rather than silently reverting to GPS.
  double? _manualLat;
  double? _manualLng;

  PrayerTimesNotifier(this._locationController, this._calculator)
    : super(const AsyncValue.loading());

  @override
  void dispose() {
    _boundaryTimer?.cancel();
    super.dispose();
  }

  /// Gets coordinates from GPS or the last known position.
  ///
  /// Note this is the *only* remaining failure path: with coordinates, times
  /// always follow.
  Future<({double lat, double lng})> _getCoordinates() async {
    final prefs = await SharedPreferences.getInstance();

    try {
      final position = await _locationController.determinePosition().timeout(
        const Duration(seconds: 10),
      );

      await prefs.setDouble('last_latitude', position.latitude);
      await prefs.setDouble('last_longitude', position.longitude);

      return (lat: position.latitude, lng: position.longitude);
    } catch (e) {
      logDebug('⚠️ GPS failed: $e');

      final savedLat = prefs.getDouble('last_latitude');
      final savedLng = prefs.getDouble('last_longitude');

      if (savedLat != null && savedLng != null) {
        logDebug('📍 Using last known location');
        return (lat: savedLat, lng: savedLng);
      }
      // Classified rather than described: the wording the user reads lives in
      // the UI layer, so it stays consistent with every other error state.
      throw AppException(
        AppErrorKind.location,
        'No GPS fix and no stored coordinates: $e',
      );
    }
  }

  /// Computes today's prayer times.
  ///
  /// If [lat] and [lng] are given they are used directly (a hand-picked city);
  /// otherwise GPS is tried, then the last known position.
  Future<void> fetchPrayerTimes({double? lat, double? lng}) async {
    _manualLat = lat;
    _manualLng = lng;

    // Keeps whatever is on screen while coordinates resolve, so a refresh
    // never blanks correct times.
    state = const AsyncValue<PrayerTimeModel>.loading().copyWithPrevious(state);

    try {
      final prefs = await SharedPreferences.getInstance();
      final method =
          prefs.getInt('calculation_method') ?? PrayerCalculator.defaultMethod;
      final offsets = PrayerOffsets.read(prefs);

      double latitude;
      double longitude;
      if (lat != null && lng != null) {
        latitude = lat;
        longitude = lng;
        logDebug('📍 Using chosen location: $latitude, $longitude');
      } else {
        final coords = await _getCoordinates();
        latitude = coords.lat;
        longitude = coords.lng;
      }

      // After Isha + 35m the day that matters is tomorrow — the next prayer is
      // tomorrow's Fajr, so that is the schedule to show and to arm alarms
      // from. The Hijri date is handled separately inside the calculator,
      // because it turns over at Maghrib rather than here.
      final now = DateTime.now();
      final today = _calculator.compute(
        latitude: latitude,
        longitude: longitude,
        date: now,
        method: method,
        userOffsets: offsets,
      );

      final targetDate =
          now.isAfter(today.isha.add(const Duration(minutes: 35)))
              ? now.add(const Duration(days: 1))
              : now;

      final model =
          targetDate == now
              ? today
              : _calculator.compute(
                latitude: latitude,
                longitude: longitude,
                date: targetDate,
                method: method,
                userOffsets: offsets,
              );

      // The displayed Hijri date follows Maghrib, not the schedule rollover.
      final hijri = _calculator.hijriNow(
        latitude: latitude,
        longitude: longitude,
        method: method,
      );

      final resolved = PrayerTimeModel(
        fajer: model.fajer,
        dhuhr: model.dhuhr,
        asr: model.asr,
        maghrib: model.maghrib,
        isha: model.isha,
        dateOnHijri: hijri,
      );

      // Still written for the native side and for the screens that read it
      // directly. Purely derived now — anything can recompute it, so a stale
      // or missing value repairs itself rather than going wrong quietly.
      await prefs.setString('cached_hijri_date', hijri);

      state = AsyncValue.data(resolved);
      logDebug('🕌 Computed prayer times locally (method=$method)');
    } catch (e, st) {
      logDebug('❌ Could not compute prayer times: $e');
      state = AsyncValue.error(AppException.from(e), st);
    } finally {
      scheduleNextDayRefresh();
    }
  }

  /// Wakes the app at the next moment the displayed day changes.
  ///
  /// Two such moments, and they are not the same one:
  ///  * **Maghrib** — the Islamic day turns over at sunset, so the Hijri date
  ///    advances here.
  ///  * **Isha + 35m** — the last prayer is done, so the *times* swap to
  ///    tomorrow's and the countdown starts targeting tomorrow's Fajr.
  void scheduleNextDayRefresh() {
    _boundaryTimer?.cancel();

    final data = state.value;
    if (data == null) {
      // Nothing computed yet; try again after midnight rather than never.
      final now = DateTime.now();
      final midnight = DateTime(now.year, now.month, now.day + 1, 0, 0, 5);
      _boundaryTimer = Timer(midnight.difference(now), refresh);
      return;
    }

    final now = DateTime.now();
    final boundaries = <DateTime>[
      data.maghrib.add(const Duration(seconds: 5)),
      data.maghrib.add(const Duration(days: 1, seconds: 5)),
      data.isha.add(const Duration(minutes: 35, seconds: 5)),
      data.isha.add(const Duration(days: 1, minutes: 35, seconds: 5)),
    ];

    // The 15s grace stops a boundary we are sitting exactly on from scheduling
    // a zero-length timer that fires straight back into itself.
    final cutoff = now.add(const Duration(seconds: 15));
    final upcoming =
        boundaries.where((b) => b.isAfter(cutoff)).toList()..sort();

    final next =
        upcoming.isNotEmpty
            ? upcoming.first
            : DateTime(now.year, now.month, now.day + 1, 0, 0, 5);

    logDebug('🕛 Next day-boundary refresh at $next');
    _boundaryTimer = Timer(next.difference(now), () {
      logDebug('🕛 Day boundary reached — recomputing');
      refresh();
    });
  }

  /// Recompute for the currently selected location.
  Future<void> refresh() => fetchPrayerTimes(lat: _manualLat, lng: _manualLng);

  /// Called when the app returns to the foreground.
  ///
  /// Computation costs nothing, so unlike the old cache-and-fetch design there
  /// is no reason to work out whether a refresh is "worth it" — just do it.
  /// A user who has travelled gets correct times immediately, and one who
  /// hasn't gets the same numbers back.
  ///
  /// A hand-picked city is left alone: choosing a city is a statement of
  /// intent, and physically moving does not revoke it.
  Future<void> checkForLocationChange() => refresh();
}

/// Provider for prayer times with loading, success, and error states
final prayerTimesProvider =
    StateNotifierProvider<PrayerTimesNotifier, AsyncValue<PrayerTimeModel>>((
      ref,
    ) {
      return PrayerTimesNotifier(
        ref.watch(locationControllerProvider),
        ref.watch(prayerCalculatorProvider),
      );
    });

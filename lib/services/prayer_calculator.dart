import 'package:adhan_dart/adhan_dart.dart';
import 'package:hijri/hijri_calendar.dart';

import 'package:myadhan/model/PrayerTimeModel.dart';
import 'package:myadhan/services/prayer_offsets.dart';

/// Computes prayer times locally, with no network of any kind.
///
/// This replaces the Aladhan HTTP API that the app used to depend on in three
/// separate places. The decision to make the switch was based on measurement,
/// not preference — see `docs/offline-calculation-validation.md`. For the
/// app's audience, no prayer time moves by more than two minutes, and only
/// Asr can move by two at all.
///
/// ## The contract with the native side
///
/// `PrayerCalculator.kt` is the Kotlin mirror of this file and **must be kept
/// in step with it**: the same method table, the same offsets, the same
/// high-latitude rule, the same polar resolution. Both are ports of the same
/// Batoul Apps algorithm and were measured agreeing on 99.944% of 12,432
/// samples to the minute, and on 100% to within one minute.
///
/// That agreement is what replaced the old `prayer_month_cache`. Dart and
/// Kotlin no longer exchange prayer data at all — they each evaluate the same
/// deterministic function of (coordinates, date, method), so there is nothing
/// left to keep in sync and no way for the two halves to silently diverge.
/// The `prayer_{id}_*` preferences still exist, but only as a derived
/// scratchpad for AlarmManager: any reader can recompute them at will, so a
/// stale or missing value is self-healing rather than a bug.
class PrayerCalculator {
  const PrayerCalculator();

  /// Aladhan's method id, kept as the stored setting so existing installs
  /// carry over untouched. 19 = Algeria.
  static const int defaultMethod = 19;

  /// Per-prayer minute offsets applied on top of the raw calculation — the
  /// Algerian ministry's precaution minutes (ihtiyat).
  ///
  /// Calibrated against the official times for Batna on 2026-12-09 (Fajr
  /// 06:04, sunrise 07:33, Dhuhr 12:29, Asr 15:05, Maghrib 17:26, Isha 18:49):
  /// with these the raw times land on every one of them. The values before
  /// were the `tune` the app once sent Aladhan (+1/+1/+2/+4/+3), which showed
  /// Fajr a minute early and Asr and Isha one and two minutes late.
  ///
  /// `PrayerCalculator.kt`'s `OFFSETS` must match.
  static const Map<Prayer, int> _offsets = {
    Prayer.fajr: 2,
    Prayer.sunrise: 0,
    Prayer.dhuhr: 1,
    Prayer.asr: 1,
    Prayer.maghrib: 4,
    Prayer.isha: 1,
  };

  /// Computes the five prayers plus sunrise for [date] at [latitude]/[longitude].
  ///
  /// [date] is interpreted as a local calendar date; the returned times are
  /// local `DateTime`s on that same date.
  ///
  /// [userOffsets] is the user's own correction per prayer id (1..5), in
  /// minutes — see `PrayerOffsets`. `PrayerCalculator.kt` applies the same
  /// values the same way, after the calculation, so the two stay in step.
  PrayerTimeModel compute({
    required double latitude,
    required double longitude,
    required DateTime date,
    int method = defaultMethod,
    Map<int, int> userOffsets = const {},
  }) {
    final times = _rawTimes(
      latitude: latitude,
      longitude: longitude,
      date: date,
      method: method,
    );

    DateTime shift(DateTime time, int id) =>
        time.add(Duration(minutes: PrayerOffsets.clamp(userOffsets[id] ?? 0)));

    return PrayerTimeModel(
      fajer: shift(times.fajr, 1),
      dhuhr: shift(times.dhuhr, 2),
      asr: shift(times.asr, 3),
      maghrib: shift(times.maghrib, 4),
      isha: shift(times.isha, 5),
      dateOnHijri: hijriFor(date),
    );
  }

  /// Sunrise is not one of the five, but the countdown and the widget both
  /// need it to reason about the gap after Fajr.
  DateTime sunriseFor({
    required double latitude,
    required double longitude,
    required DateTime date,
    int method = defaultMethod,
  }) {
    return _rawTimes(
      latitude: latitude,
      longitude: longitude,
      date: date,
      method: method,
    ).sunrise;
  }

  /// The Hijri date in effect at [at], which turns over at **Maghrib**.
  ///
  /// The Islamic day begins at sunset, so from Maghrib onward the date in
  /// effect is the next Gregorian day's. This keeps the displayed date in step
  /// with the prayer schedule: Maghrib and Isha of a given evening belong to
  /// the Islamic day that has just begun, not the one that just ended.
  String hijriNow({
    required double latitude,
    required double longitude,
    int method = defaultMethod,
    DateTime? at,
  }) {
    final now = at ?? DateTime.now();
    final today = _rawTimes(
      latitude: latitude,
      longitude: longitude,
      date: now,
      method: method,
    );

    if (now.isBefore(today.maghrib)) return hijriFor(now);
    return hijriFor(now.add(const Duration(days: 1)));
  }

  /// Formats [date]'s Hijri equivalent the way the UI has always shown it:
  /// `"<day> <arabic month name> <year>"`.
  ///
  /// Umm al-Qura, which reproduced the Aladhan values this app used to display
  /// on 365 of 365 days — so no user sees their date change.
  String hijriFor(DateTime date) {
    final h = HijriCalendar.fromDate(date);
    final month = _arabicMonths[(h.hMonth - 1).clamp(0, 11)];
    return '${h.hDay} $month ${h.hYear}';
  }

  /// The month names the app rendered when Aladhan supplied them. The
  /// calendar libraries return numbers, so these have to ship with the app.
  static const List<String> _arabicMonths = [
    'مُحَرَّم',
    'صَفَر',
    'رَبيع الأوّل',
    'رَبيع الثاني',
    'جُمادى الأولى',
    'جُمادى الآخرة',
    'رَجَب',
    'شَعْبان',
    'رَمَضان',
    'شَوّال',
    'ذُو القَعْدة',
    'ذُو الحِجّة',
  ];

  _Times _rawTimes({
    required double latitude,
    required double longitude,
    required DateTime date,
    required int method,
  }) {
    final spec = _specFor(method);
    final utcDate = DateTime.utc(date.year, date.month, date.day);

    final prayerTimes = _resolvePolar(
      date: utcDate,
      latitude: latitude,
      longitude: longitude,
      params: parametersFor(method),
    );

    // adhan_dart returns UTC instants; the app works in local wall-clock time
    // throughout (the `HH:mm` strings, the alarm triggers, the countdown).
    DateTime local(DateTime utc) => utc.toLocal();

    var maghrib = local(prayerTimes.maghrib);

    // Jafari and Tehran define Maghrib by a sun angle rather than by sunset —
    // roughly twenty minutes later at this latitude, which is far too large to
    // wave through, and `adhan2` exposes no `maghribAngle` to match it with.
    //
    // Rather than re-implement solar geometry (and risk the two languages
    // drifting), ask the library the same question in the form it does
    // support: Isha *is* "the time the sun reaches angle X after noon", so a
    // throwaway calculation with ishaAngle set to the Maghrib angle yields
    // exactly the instant wanted. Public API only, identical in both engines.
    final maghribAngle = spec.maghribAngle;
    if (maghribAngle != null) {
      final viaAngle = _resolvePolar(
        date: utcDate,
        latitude: latitude,
        longitude: longitude,
        params: CalculationParameters(
          method: CalculationMethod.other,
          fajrAngle: spec.fajrAngle,
          ishaAngle: maghribAngle,
          madhab: Madhab.shafi,
          highLatitudeRule: HighLatitudeRule.twilightAngle,
          rounding: Rounding.nearest,
        ),
      );
      // No adjustments were applied to the throwaway calculation, so the app's
      // own Maghrib offset and the method adjustment are added here instead.
      maghrib = local(viaAngle.isha).add(
        Duration(
          minutes:
              _offsets[Prayer.maghrib]! +
              (spec.adjustments[Prayer.maghrib] ?? 0),
        ),
      );
    }

    return _Times(
      fajr: local(prayerTimes.fajr),
      sunrise: local(prayerTimes.sunrise),
      dhuhr: local(prayerTimes.dhuhr),
      asr: local(prayerTimes.asr),
      maghrib: maghrib,
      isha: local(prayerTimes.isha),
    );
  }

  _MethodSpec _specFor(int method) =>
      _methods[method] ?? _methods[defaultMethod]!;

  /// Computes a day that actually makes sense, even inside the polar circles.
  ///
  /// Where the sun never rises or never sets, twilight-based prayer times are
  /// not merely inaccurate — they are undefined, and the two libraries fail
  /// differently: `adhan_dart` returns a scrambled day (Fajr at 20:47, Maghrib
  /// at 08:32) while `adhan2` throws outright. Neither is acceptable in a
  /// countdown notification or a home screen widget.
  ///
  /// `adhan_dart` nominally offers `PolarCircleResolution`, but in 2.0.1 all
  /// three settings return byte-identical output — it does nothing. So the
  /// resolution is done here instead, which has the side benefit of being
  /// implementable identically in Kotlin and therefore keeping the two engines
  /// in agreement where the libraries themselves would not be.
  ///
  /// The approach is *aqrab balad* ("nearest locality"): step the latitude
  /// toward the equator until the sun behaves, and use the times from there.
  /// The alternative, *aqrab yaum* ("nearest day"), borrows a different date's
  /// times, which drifts further as the polar season lengthens.
  PrayerTimes _resolvePolar({
    required DateTime date,
    required double latitude,
    required double longitude,
    required CalculationParameters params,
  }) {
    final direct = PrayerTimes(
      date: date,
      coordinates: Coordinates(latitude, longitude),
      calculationParameters: params,
    );
    if (_isCoherent(direct)) return direct;

    // 0.5 degrees is about 55km — fine enough that the substitute locality is
    // a plausible neighbour, coarse enough to converge quickly. Twenty steps
    // reaches from the pole to roughly the Arctic Circle.
    final sign = latitude.isNegative ? -1 : 1;
    for (var step = 1; step <= 20; step++) {
      final adjusted = latitude - sign * step * 0.5;
      final candidate = PrayerTimes(
        date: date,
        coordinates: Coordinates(adjusted, longitude),
        calculationParameters: params,
      );
      if (_isCoherent(candidate)) return candidate;
    }

    // Nothing worked. Returning the direct result keeps the caller's contract;
    // it is no worse than what every version of this app has shown until now.
    return direct;
  }

  /// A day is coherent when the prayers run forward in order.
  ///
  /// This is deliberately the weakest check that still catches the failure:
  /// the polar output is not subtly wrong, it is Maghrib-before-Fajr wrong.
  static bool _isCoherent(PrayerTimes times) {
    final ordered = [
      times.fajr,
      times.sunrise,
      times.dhuhr,
      times.asr,
      times.maghrib,
      times.isha,
    ];
    for (var i = 1; i < ordered.length; i++) {
      if (!ordered[i].isAfter(ordered[i - 1])) return false;
    }
    // Ordering alone, deliberately. A span check was tempting but wrong: at
    // 59°N in June, Fajr around 01:00 and Isha around 23:30 are twenty-two
    // hours apart and entirely correct, so bounding the span rejected every
    // valid substitute latitude and the resolution silently did nothing.
    return true;
  }

  /// Translates an Aladhan method id into calculation parameters.
  ///
  /// The ids are Aladhan's because that is what `calculation_method` has
  /// always stored and what `SettingsScreen` writes; keeping them means every
  /// existing install keeps the method its user chose.
  ///
  /// Angles are transcribed from Aladhan's own `/v1/methods` endpoint and are
  /// verified against a recorded fixture in `test/method_coverage_test.dart`,
  /// so a transcription error cannot go unnoticed.
  CalculationParameters parametersFor(int method) {
    final spec = _specFor(method);

    return CalculationParameters(
      // Moonsighting is not an angle at all — the library special-cases this
      // enum value to run its seasonal Fajr/Isha algorithm, which nothing in
      // a parameter table can reproduce. `adhan2` has the same value, so the
      // two engines stay in step.
      method:
          spec.moonsighting
              ? CalculationMethod.moonsightingCommittee
              : CalculationMethod.other,
      fajrAngle: spec.fajrAngle,
      ishaAngle: spec.ishaAngle,
      ishaInterval: spec.ishaInterval,
      madhab: Madhab.shafi,
      // Aladhan's own default is ANGLE_BASED; matching it keeps high-latitude
      // users on the behaviour they already had.
      highLatitudeRule: HighLatitudeRule.twilightAngle,
      rounding: Rounding.nearest,
      // Note: adhan_dart 2.0.1's own `polarCircleResolution` is a no-op — all
      // three values return identical output — so polar handling lives in
      // [_resolvePolar] instead.
      adjustments: Map<Prayer, int>.from(_offsets),
      // Several authorities publish fixed per-prayer corrections on top of
      // their angles — Diyanet's +7 on Maghrib, Morocco's +5 on Dhuhr, and so
      // on. They are part of the method's definition, not a preference, and
      // omitting them put those methods out by up to seven minutes. Held in
      // this table rather than taken from the library's own presets because
      // `adhan2` has no preset for Morocco, Portugal, Tehran or Jafari, and
      // the two engines must agree.
      methodAdjustments: Map<Prayer, int>.from(spec.adjustments),
    );
  }

  /// Fajr/Isha parameters per Aladhan method id, plus each authority's own
  /// published per-prayer corrections.
  ///
  /// `ishaInterval` (minutes after Maghrib) replaces the angle for the Umm
  /// al-Qura family. `maghribAngle` replaces sunset for the Jafari family.
  /// Values cross-checked against Aladhan's `/v1/methods` and against the
  /// Batoul Apps presets, and enforced by `test/method_coverage_test.dart`.
  static const Map<int, _MethodSpec> _methods = {
    0: _MethodSpec(16.0, 14.0, maghribAngle: 4.0), // Jafari
    1: _MethodSpec(18.0, 18.0), // Karachi
    2: _MethodSpec(15.0, 15.0), // ISNA
    3: _MethodSpec(18.0, 17.0), // Muslim World League
    4: _MethodSpec(18.5, 0.0, ishaInterval: 90), // Umm Al-Qura
    5: _MethodSpec(19.5, 17.5), // Egypt
    7: _MethodSpec(17.7, 14.0, maghribAngle: 4.5), // Tehran
    8: _MethodSpec(19.5, 0.0, ishaInterval: 90), // Gulf Region
    9: _MethodSpec(18.0, 17.5), // Kuwait
    10: _MethodSpec(18.0, 0.0, ishaInterval: 90), // Qatar
    11: _MethodSpec(20.0, 18.0, adjustments: {Prayer.dhuhr: 1}), // Singapore
    12: _MethodSpec(12.0, 12.0), // France (UOIF)
    13: _MethodSpec(
      18.0,
      17.0,
      adjustments: {
        Prayer.sunrise: -7,
        Prayer.dhuhr: 5,
        Prayer.asr: 4,
        Prayer.maghrib: 7,
      },
    ), // Turkey (Diyanet)
    14: _MethodSpec(16.0, 15.0), // Russia
    // The library's own preset adds dhuhr+5/maghrib+3 here; Aladhan does not,
    // and the coverage test showed those corrections landing as pure error.
    15: _MethodSpec(18.0, 18.0, moonsighting: true), // Moonsighting Committee
    // Asr is deliberately absent: the preset carries +3 but Aladhan applies
    // none, which the coverage test caught as a consistent 3-4 minute error.
    16: _MethodSpec(
      18.2,
      18.2,
      adjustments: {Prayer.sunrise: -3, Prayer.dhuhr: 3, Prayer.maghrib: 3},
    ), // Dubai
    17: _MethodSpec(20.0, 18.0), // Malaysia (JAKIM)
    18: _MethodSpec(18.0, 18.0), // Tunisia
    19: _MethodSpec(18.0, 17.0), // Algeria — the default
    20: _MethodSpec(20.0, 18.0), // Indonesia (KEMENAG)
    21: _MethodSpec(
      19.0,
      17.0,
      adjustments: {Prayer.sunrise: -3, Prayer.dhuhr: 5, Prayer.maghrib: 5},
    ), // Morocco
    // Isha is an interval measured from Maghrib, and Aladhan measures it from
    // the *adjusted* Maghrib — so the +3 has to be repeated on Isha to land in
    // the same place.
    22: _MethodSpec(
      18.0,
      0.0,
      ishaInterval: 77,
      adjustments: {Prayer.dhuhr: 5, Prayer.maghrib: 3, Prayer.isha: 3},
    ), // Portugal
    23: _MethodSpec(18.0, 18.0, adjustments: {Prayer.maghrib: 5}), // Jordan
  };
}

/// Parameters for one calculation method.
class _MethodSpec {
  final double fajrAngle;
  final double ishaAngle;

  /// Minutes after Maghrib, for methods that define Isha as an interval
  /// rather than an angle. Zero means "use [ishaAngle]".
  final int ishaInterval;

  /// Sun angle defining Maghrib, for the Jafari family, which does not use
  /// sunset. Null means "use sunset".
  final double? maghribAngle;

  /// The authority's own published per-prayer corrections, in minutes. These
  /// are part of the method's definition — omitting them put Turkey out by
  /// seven minutes and Morocco by five.
  final Map<Prayer, int> adjustments;

  /// The Moonsighting Committee's seasonal Fajr/Isha algorithm, which is not
  /// expressible as a fixed angle and is selected by enum in both engines.
  final bool moonsighting;

  const _MethodSpec(
    this.fajrAngle,
    this.ishaAngle, {
    this.ishaInterval = 0,
    this.maghribAngle,
    this.adjustments = const {},
    this.moonsighting = false,
  });
}

class _Times {
  final DateTime fajr;
  final DateTime sunrise;
  final DateTime dhuhr;
  final DateTime asr;
  final DateTime maghrib;
  final DateTime isha;

  const _Times({
    required this.fajr,
    required this.sunrise,
    required this.dhuhr,
    required this.asr,
    required this.maghrib,
    required this.isha,
  });
}

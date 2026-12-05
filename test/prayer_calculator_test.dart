import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:myadhan/services/prayer_calculator.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Measures the **production** calculator against a frozen recording of the
/// Aladhan API the app used to depend on.
///
/// This is the regression net for the switch to local computation: it is the
/// difference between "we believe the times are right" and "the times a user
/// sees have not moved". A library upgrade, a retuned offset or a typo in the
/// method table fails here rather than quietly shifting somebody's Fajr.
///
/// Fixture: `test/fixtures/aladhan_reference.json`, a full year for six
/// cities across both hemispheres — 2,190 days, 13,140 prayer times.
/// (`dart run tool/record_aladhan_fixtures.dart`)
void main() {
  const calculator = PrayerCalculator();
  const prayers = ['fajr', 'sunrise', 'dhuhr', 'asr', 'maghrib', 'isha'];

  /// Above this, twilight definitions stop being well posed. Aladhan itself
  /// breaks down here — it collapsed several prayers onto one instant on 678
  /// of its own rows — so these cities are reported, not scored.
  const polarLatitude = 60.0;

  late Map<String, dynamic> fixture;

  setUpAll(() {
    tzdata.initializeTimeZones();
    final file = File('test/fixtures/aladhan_reference.json');
    if (!file.existsSync()) {
      fail(
        'Missing ${file.path}. Run: dart run tool/record_aladhan_fixtures.dart',
      );
    }
    fixture = json.decode(file.readAsStringSync()) as Map<String, dynamic>;
  });

  /// Deviations in minutes for one city, keyed by prayer.
  ///
  /// The calculator returns times in the *device's* zone, which in production
  /// is the user's — they are, after all, at those coordinates. A test machine
  /// is not, so each instant is re-projected into the city's own zone before
  /// comparison. Without this, every DST-observing city reads as exactly 60
  /// minutes wrong.
  Map<String, List<int>> deviationsFor(Map<String, dynamic> city) {
    final latitude = (city['lat'] as num).toDouble();
    final longitude = (city['lng'] as num).toDouble();
    final zone = tz.getLocation(city['tz'] as String);
    int cityMinutes(DateTime deviceLocal) {
      final there = tz.TZDateTime.from(deviceLocal.toUtc(), zone);
      return there.hour * 60 + there.minute;
    }

    final offsets =
        (fixture['spec'] as Map<String, dynamic>)['offsets']
            as Map<String, dynamic>;

    final result = {for (final p in prayers) p: <int>[]};

    for (final rawDay in city['days'] as List<dynamic>) {
      final day = rawDay as Map<String, dynamic>;
      final values =
          prayers.map((p) => (day[p] as String).split(' ').first).toList();
      // Aladhan emits one identical instant for several prayers when the sun
      // never reaches the required angle. Those rows measure the reference
      // failing, not this calculator.
      if (values.toSet().length < values.length - 1) continue;

      final date = DateTime.parse(day['date'] as String);
      final computed = calculator.compute(
        latitude: latitude,
        longitude: longitude,
        date: date,
      );
      final sunrise = calculator.sunriseFor(
        latitude: latitude,
        longitude: longitude,
        date: date,
      );

      final local = <String, DateTime>{
        'fajr': computed.fajer,
        'sunrise': sunrise,
        'dhuhr': computed.dhuhr,
        'asr': computed.asr,
        'maghrib': computed.maghrib,
        'isha': computed.isha,
      };

      for (final prayer in prayers) {
        final raw = (day[prayer] as String).split(' ').first.split(':');
        final reference =
            (int.parse(raw[0]) * 60 +
                int.parse(raw[1]) +
                (offsets[prayer] as int)) %
            1440;
        final mine = cityMinutes(local[prayer]!);

        var diff = mine - reference;
        if (diff > 720) diff -= 1440;
        if (diff < -720) diff += 1440;
        result[prayer]!.add(diff.abs());
      }
    }

    return result;
  }

  List<Map<String, dynamic>> citiesWhere(bool Function(double lat) test) {
    return (fixture['cities'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .where((c) => test((c['lat'] as num).toDouble()))
        .toList();
  }

  test('Algeria — no prayer time moves by more than 2 minutes', () {
    for (final city in citiesWhere(
      (_) => true,
    ).where((c) => c['name'] == 'Algiers' || c['name'] == 'Batna')) {
      final deviations = deviationsFor(city);

      for (final prayer in prayers) {
        final values = deviations[prayer]!;
        expect(values, isNotEmpty);
        final max = values.reduce((a, b) => a > b ? a : b);

        // Asr is the only prayer that can reach 2: at any latitude the two
        // solar models disagree slightly, and Asr's shadow-angle threshold
        // amplifies that more than a fixed twilight angle does.
        final bound = prayer == 'asr' ? 2 : 1;
        expect(
          max,
          lessThanOrEqualTo(bound),
          reason:
              '${city['name']} $prayer deviated by ${max}m '
              '(bound ${bound}m) across ${values.length} days',
        );
      }
    }
  });

  test('non-polar cities worldwide stay within the documented bounds', () {
    for (final city in citiesWhere((lat) => lat.abs() < polarLatitude)) {
      final deviations = deviationsFor(city);

      for (final prayer in prayers) {
        final values = deviations[prayer]!;
        final max = values.reduce((a, b) => a > b ? a : b);

        // Asr near the winter solstice at ~60° is numerically ill-conditioned:
        // the sun barely clears the shadow angle, so it crosses it almost
        // horizontally and a tiny model difference becomes minutes. Measured
        // at 7m for Oslo; everything else is within a minute.
        final bound = prayer == 'asr' ? 8 : 1;
        expect(
          max,
          lessThanOrEqualTo(bound),
          reason: '${city['name']} $prayer deviated by ${max}m',
        );
      }
    }
  });

  group('polar latitudes', () {
    // The old API returned Fajr = Sunrise = Maghrib = Isha = 00:45 during
    // polar day. These tests exist to make sure the replacement never ships
    // something equally nonsensical, because the failure is silent.
    const tromso = (lat: 69.6492, lng: 18.9553, tz: 'Europe/Oslo');

    /// Times come back in the device's zone; on a test machine that is not
    /// Tromsø's, so calendar-day assertions have to be made where the city is.
    DateTime inCityZone(DateTime deviceLocal) =>
        tz.TZDateTime.from(deviceLocal.toUtc(), tz.getLocation(tromso.tz));

    test('produces a coherent, ordered day even inside the Arctic Circle', () {
      // Solstices are the worst cases in each direction.
      for (final date in [DateTime(2026, 6, 21), DateTime(2026, 12, 21)]) {
        final times = calculator.compute(
          latitude: tromso.lat,
          longitude: tromso.lng,
          date: date,
        );

        final ordered = [
          times.fajer,
          times.dhuhr,
          times.asr,
          times.maghrib,
          times.isha,
        ];

        for (var i = 1; i < ordered.length; i++) {
          expect(
            ordered[i].isAfter(ordered[i - 1]),
            isTrue,
            reason:
                'on $date the prayers are out of order: '
                '${ordered.map((d) => '${d.hour}:${d.minute}').join(' → ')}',
          );
        }

        // The day starts where it was asked to, and stays one day long.
        //
        // Not "every prayer falls on the requested date": at 59°N in June —
        // which is where the polar resolution lands Tromsø — Isha genuinely
        // falls after midnight, so requiring a single calendar day would
        // reject correct output.
        final first = inCityZone(ordered.first);
        expect(
          first.day,
          date.day,
          reason: 'on $date the day began on ${first.day} in ${tromso.tz}',
        );
        expect(
          ordered.last.difference(ordered.first).inHours,
          lessThan(24),
          reason: 'on $date the prayers span more than a day',
        );
      }
    });

    test('never returns the same instant for several prayers', () {
      // Exactly the degenerate output the API produced, and the reason a
      // polar resolution had to be configured rather than left at its default.
      for (var day = 1; day <= 28; day++) {
        final date = DateTime(2026, 6, day);
        final times = calculator.compute(
          latitude: tromso.lat,
          longitude: tromso.lng,
          date: date,
        );
        final distinct = {
          times.fajer,
          times.dhuhr,
          times.asr,
          times.maghrib,
          times.isha,
        };
        expect(distinct.length, 5, reason: 'collapsed prayers on $date');
      }
    });
  });

  group('Hijri date', () {
    test('turns over at Maghrib, not at midnight', () {
      const algiers = (lat: 36.7538, lng: 3.0588);
      final date = DateTime(2026, 7, 30);

      final times = calculator.compute(
        latitude: algiers.lat,
        longitude: algiers.lng,
        date: date,
      );

      final beforeMaghrib = calculator.hijriNow(
        latitude: algiers.lat,
        longitude: algiers.lng,
        at: times.maghrib.subtract(const Duration(minutes: 1)),
      );
      final afterMaghrib = calculator.hijriNow(
        latitude: algiers.lat,
        longitude: algiers.lng,
        at: times.maghrib.add(const Duration(minutes: 1)),
      );

      expect(beforeMaghrib, isNot(afterMaghrib));
      expect(beforeMaghrib, calculator.hijriFor(date));
      expect(
        afterMaghrib,
        calculator.hijriFor(date.add(const Duration(days: 1))),
      );
    });

    test('does not advance a second time at Gregorian midnight', () {
      const algiers = (lat: 36.7538, lng: 3.0588);

      final lateEvening = calculator.hijriNow(
        latitude: algiers.lat,
        longitude: algiers.lng,
        at: DateTime(2026, 7, 30, 23, 30),
      );
      final afterMidnight = calculator.hijriNow(
        latitude: algiers.lat,
        longitude: algiers.lng,
        at: DateTime(2026, 7, 31, 0, 30),
      );

      expect(afterMidnight, lateEvening);
    });

    test('renders the Arabic month names the app has always shown', () {
      final hijri = calculator.hijriFor(DateTime(2026, 7, 30));
      expect(hijri, contains('صَفَر'));
      expect(hijri, contains('1448'));
    });
  });
}

// Records a year of Aladhan prayer times as immutable reference fixtures.
//
// Run from the repo root:
//
//     dart run tool/record_aladhan_fixtures.dart
//
// This exists so the validation harness measures against a *frozen* snapshot
// of what the production app currently serves its users. Hitting the live API
// from tests would make the results depend on network availability and on
// Aladhan not changing its output — neither of which belongs in a measurement
// we intend to base an architectural decision on.
//
// The recorded file is the single source of truth for both the Dart and the
// Kotlin harness: parameters, cities and reference times all come from it, so
// the two languages cannot drift apart in what they think they're testing.
//
// Nothing here is part of the app. It never ships.

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// The exact parameters the production app uses today.
///
/// `method: 19` is Aladhan's "Algeria" (Ministry of Religious Affairs and
/// Wakfs) — verified against /v1/methods to be Fajr 18° / Isha 17°, with no
/// proprietary table behind it. `school: 0` is Shafi (standard Asr).
///
/// The offsets are the app's own (`_offsets` in prayer_calculator.dart), not
/// sent to the API: the fixture holds raw API times and the tests add these.
const _method = 19;
const _school = 0;
const _fajrAngle = 18.0;
const _ishaAngle = 17.0;
const _offsets = {
  'fajr': 2,
  'sunrise': 0,
  'dhuhr': 1,
  'asr': 1,
  'maghrib': 4,
  'isha': 1,
};

/// Deliberately spans both hemispheres and the full latitude range the
/// algorithm has to cope with — including one city inside the Arctic Circle,
/// where twilight-based calculation is known to break down and where any
/// disagreement between the API and a local library will be at its worst.
const _cities = [
  {
    'name': 'Algiers',
    'lat': 36.7538,
    'lng': 3.0588,
    'tz': 'Africa/Algiers',
    'note': 'Primary audience. UTC+1 year round, no DST.',
  },
  {
    'name': 'Batna',
    'lat': 35.5560,
    'lng': 6.1741,
    'tz': 'Africa/Algiers',
    'note': 'Second Algerian city, inland, different longitude.',
  },
  {
    'name': 'Oslo',
    'lat': 59.9139,
    'lng': 10.7522,
    'tz': 'Europe/Oslo',
    'note': 'High-latitude European. Observes DST.',
  },
  {
    'name': 'Tromso',
    'lat': 69.6492,
    'lng': 18.9553,
    'tz': 'Europe/Oslo',
    'note': 'Inside the Arctic Circle — midnight sun and polar night. '
        'The worst case for any twilight-angle calculation.',
  },
  {
    'name': 'Singapore',
    'lat': 1.3521,
    'lng': 103.8198,
    'tz': 'Asia/Singapore',
    'note': 'Near-equatorial. Almost no seasonal variation.',
  },
  {
    'name': 'CapeTown',
    'lat': -33.9249,
    'lng': 18.4241,
    'tz': 'Africa/Johannesburg',
    'note': 'Southern hemisphere — seasons inverted.',
  },
];

/// A full calendar year, so every season is covered for both hemispheres
/// rather than sampled. 12 requests per city instead of one per day.
const _year = 2026;

Future<void> main() async {
  final client = http.Client();
  final cities = <Map<String, dynamic>>[];

  try {
    for (final city in _cities) {
      final days = <Map<String, String>>[];
      stdout.write('${city['name']}: ');

      for (var month = 1; month <= 12; month++) {
        final uri = Uri.parse(
          'https://api.aladhan.com/v1/calendar/$_year/$month'
          '?latitude=${city['lat']}&longitude=${city['lng']}'
          '&method=$_method&school=$_school',
        );

        final body = await _getWithRetry(client, uri);
        if (body == null) {
          stderr.writeln('\nFAILED: ${city['name']} $_year-$month');
          exit(1);
        }

        final decoded = json.decode(body) as Map<String, dynamic>;
        for (final entry in decoded['data'] as List<dynamic>) {
          final e = entry as Map<String, dynamic>;
          final timings = e['timings'] as Map<String, dynamic>;
          final g = (e['date'] as Map<String, dynamic>)['gregorian']
              as Map<String, dynamic>;
          final p = (g['date'] as String).split('-'); // DD-MM-YYYY

          days.add({
            'date': '${p[2]}-${p[1]}-${p[0]}',
            // Stored raw, exactly as the API returns them — the "(CET)"
            // suffix is stripped by the harness, not here, so the fixture
            // stays a faithful record of the response.
            'fajr': timings['Fajr'] as String,
            'sunrise': timings['Sunrise'] as String,
            'dhuhr': timings['Dhuhr'] as String,
            'asr': timings['Asr'] as String,
            'maghrib': timings['Maghrib'] as String,
            'isha': timings['Isha'] as String,
            // Recorded so the Hijri dependency can be validated too: it is
            // the one field the app takes from the API that is not a prayer
            // time, and no prayer-time library supplies it.
            'hijri': _hijriOf(e),
            'hijriDay': ((e['date'] as Map)['hijri'] as Map)['day'] as String,
            'hijriMonth': (((e['date'] as Map)['hijri'] as Map)['month']
                as Map)['number'].toString(),
            'hijriYear': ((e['date'] as Map)['hijri'] as Map)['year'] as String,
          });
        }

        stdout.write('.');
        // Courtesy pause — this is a free public API.
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }

      stdout.writeln(' ${days.length} days');
      cities.add({...city, 'days': days});
    }
  } finally {
    client.close();
  }

  final out = {
    'generatedAt': DateTime.now().toUtc().toIso8601String(),
    'source': 'https://api.aladhan.com/v1/calendar',
    'year': _year,
    'spec': {
      'method': _method,
      'methodName': 'Algeria — Ministry of Religious Affairs and Wakfs',
      'fajrAngle': _fajrAngle,
      'ishaAngle': _ishaAngle,
      'school': _school,
      'madhab': 'shafi',
      // Read from the API's own `meta` block rather than assumed: Aladhan
      // defaults to ANGLE_BASED, which is `twilightAngle` in adhan_dart /
      // `TwilightAngle` in adhan2.
      'latitudeAdjustmentMethod': 'ANGLE_BASED',
      'highLatitudeRule': 'twilightAngle',
      'rounding': 'nearest',
      'offsets': _offsets,
    },
    'cities': cities,
  };

  final file = File('test/fixtures/aladhan_reference.json');
  await file.parent.create(recursive: true);
  await file.writeAsString(const JsonEncoder.withIndent('  ').convert(out));

  final totalDays =
      cities.fold<int>(0, (sum, c) => sum + (c['days'] as List).length);
  stdout.writeln('\nWrote ${file.path}');
  stdout.writeln('$totalDays days across ${cities.length} cities '
      '(${totalDays * 6} individual prayer times)');
}

/// The exact string the app builds today — see
/// `prayer_times_api_service.dart` and `AladhanApiClient.kt`, which both
/// assemble `"<day> <arabic month name> <year>"` from this same field.
String _hijriOf(Map<String, dynamic> entry) {
  final h = (entry['date'] as Map<String, dynamic>)['hijri']
      as Map<String, dynamic>;
  return '${h['day']} ${(h['month'] as Map)['ar']} ${h['year']}';
}

Future<String?> _getWithRetry(http.Client client, Uri uri) async {
  for (var attempt = 0; attempt < 3; attempt++) {
    try {
      final response =
          await client.get(uri).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded is Map && decoded['code'] == 200) return response.body;
      }
      stderr.write('[HTTP ${response.statusCode}, retrying] ');
    } catch (e) {
      stderr.write('[$e, retrying] ');
    }
    await Future<void>.delayed(Duration(seconds: 2 * (attempt + 1)));
  }
  return null;
}

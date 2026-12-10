// Records one month of Aladhan output for **every calculation method the
// settings screen offers**, so the local method table can be validated
// rather than trusted.
//
//     dart run tool/record_method_fixtures.dart
//
// The main fixture (`record_aladhan_fixtures.dart`) covers many cities and a
// full year for one method. This covers many methods for one city and one
// month — the other axis. Together they answer "is the algorithm right?" and
// "is the parameter table right?", which are different questions and fail in
// different ways.
//
// One month rather than a year keeps this to 23 requests instead of 276; a
// wrong angle shows up on day one, it does not need a year to reveal itself.

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Every id offered by `SettingsScreen._calculationMethods`, in that order.
const _methodIds = [19, 4, 5, 3, 2, 1, 13, 7, 0, 8, 9, 10, 11, 12, 14, 15, 16,
                    17, 18, 20, 21, 22, 23];

const _city = {
  'name': 'Algiers',
  'lat': 36.7538,
  'lng': 3.0588,
  'tz': 'Africa/Algiers',
};

/// June: long days, so Isha-interval methods and twilight-angle methods are
/// maximally separated and a wrong parameter cannot hide.
const _year = 2026;
const _month = 6;

Future<void> main() async {
  final client = http.Client();
  final methods = <Map<String, dynamic>>[];

  try {
    // The authoritative parameter table, recorded alongside the times so the
    // local table can be diffed against it directly.
    final methodsBody = await _get(client,
        Uri.parse('https://api.aladhan.com/v1/methods'));
    final methodMeta =
        (json.decode(methodsBody!)['data'] as Map<String, dynamic>);

    for (final id in _methodIds) {
      stdout.write('method $id ');

      final uri = Uri.parse(
        'https://api.aladhan.com/v1/calendar/$_year/$_month'
        '?latitude=${_city['lat']}&longitude=${_city['lng']}'
        '&method=$id&school=0',
      );

      final body = await _get(client, uri);
      if (body == null) {
        stderr.writeln('FAILED for method $id');
        exit(1);
      }

      final decoded = json.decode(body) as Map<String, dynamic>;
      final days = <Map<String, String>>[];
      for (final entry in decoded['data'] as List<dynamic>) {
        final e = entry as Map<String, dynamic>;
        final t = e['timings'] as Map<String, dynamic>;
        final g = (e['date'] as Map)['gregorian'] as Map<String, dynamic>;
        final p = (g['date'] as String).split('-');
        days.add({
          'date': '${p[2]}-${p[1]}-${p[0]}',
          'fajr': t['Fajr'] as String,
          'sunrise': t['Sunrise'] as String,
          'dhuhr': t['Dhuhr'] as String,
          'asr': t['Asr'] as String,
          'maghrib': t['Maghrib'] as String,
          'isha': t['Isha'] as String,
        });
      }

      final meta = methodMeta.values
          .whereType<Map<String, dynamic>>()
          .firstWhere((m) => m['id'] == id, orElse: () => <String, dynamic>{});

      methods.add({
        'id': id,
        'name': meta['name'],
        'params': meta['params'],
        'days': days,
      });

      stdout.writeln('${days.length} days');
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
  } finally {
    client.close();
  }

  final file = File('test/fixtures/aladhan_methods.json');
  await file.parent.create(recursive: true);
  await file.writeAsString(const JsonEncoder.withIndent('  ').convert({
    'generatedAt': DateTime.now().toUtc().toIso8601String(),
    'city': _city,
    'year': _year,
    'month': _month,
    'school': 0,
    'offsets': {
      'fajr': 2, 'sunrise': 0, 'dhuhr': 1, 'asr': 1, 'maghrib': 4, 'isha': 1,
    },
    'methods': methods,
  }));

  stdout.writeln('\nWrote ${file.path} (${methods.length} methods)');
}

Future<String?> _get(http.Client client, Uri uri) async {
  for (var attempt = 0; attempt < 3; attempt++) {
    try {
      final r = await client.get(uri).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return r.body;
    } catch (_) {}
    await Future<void>.delayed(Duration(seconds: 2 * (attempt + 1)));
  }
  return null;
}

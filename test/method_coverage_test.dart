import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:myadhan/services/prayer_calculator.dart';

/// Validates the method table in [PrayerCalculator] against what the Aladhan
/// API actually returned for each method.
///
/// The main validation measured one method very thoroughly. This measures
/// every method the settings screen offers, because those are different
/// failure modes: the first catches a wrong *algorithm*, this catches a wrong
/// *number* — a transposed angle in a table of 23 entries, which no amount of
/// astronomical accuracy would save us from.
///
/// Fixture: `test/fixtures/aladhan_methods.json`
/// (`dart run tool/record_method_fixtures.dart`)
void main() {
  const calculator = PrayerCalculator();
  const prayers = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];

  late Map<String, dynamic> fixture;

  setUpAll(() {
    final file = File('test/fixtures/aladhan_methods.json');
    if (!file.existsSync()) {
      fail(
        'Missing ${file.path}. Run: dart run tool/record_method_fixtures.dart',
      );
    }
    fixture = json.decode(file.readAsStringSync()) as Map<String, dynamic>;
  });

  /// The fixture city, in its own timezone. Times are compared as local
  /// wall-clock minutes, which is what the app displays and schedules on.
  ({int max, double withinTwo, List<String> worst}) measure(int methodId) {
    final city = fixture['city'] as Map<String, dynamic>;
    final latitude = (city['lat'] as num).toDouble();
    final longitude = (city['lng'] as num).toDouble();

    final method = (fixture['methods'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .firstWhere((m) => m['id'] == methodId);

    final offsets = (fixture['offsets'] as Map<String, dynamic>);

    var max = 0;
    var withinTwo = 0;
    var total = 0;
    final worst = <String>[];

    for (final rawDay in method['days'] as List<dynamic>) {
      final day = rawDay as Map<String, dynamic>;
      final date = DateTime.parse(day['date'] as String);

      final computed = calculator.compute(
        latitude: latitude,
        longitude: longitude,
        date: date,
        method: methodId,
      );

      final local = {
        'fajr': computed.fajer,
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
        final mine = local[prayer]!.hour * 60 + local[prayer]!.minute;

        var diff = mine - reference;
        if (diff > 720) diff -= 1440;
        if (diff < -720) diff += 1440;
        final abs = diff.abs();

        total++;
        if (abs <= 2) withinTwo++;
        if (abs > max) max = abs;
        if (abs > 2 && worst.length < 3) {
          worst.add(
            '${day['date']} $prayer ref=${_fmt(reference)} '
            'got=${_fmt(mine)} ${diff >= 0 ? '+' : ''}${diff}m',
          );
        }
      }
    }

    return (max: max, withinTwo: 100 * withinTwo / total, worst: worst);
  }

  test('every calculation method offered in settings is reproduced locally', () {
    final report =
        StringBuffer()
          ..writeln('\n${'=' * 78}')
          ..writeln('METHOD TABLE COVERAGE — PrayerCalculator vs Aladhan')
          ..writeln('=' * 78)
          ..writeln(
            'City: ${(fixture['city'] as Map)['name']}  '
            '${fixture['year']}-${fixture['month']}  (30 days x 5 prayers each)',
          )
          ..writeln()
          ..writeln(
            '  ${'id'.padLeft(3)}  ${'name'.padRight(34)}'
            '${'max'.padLeft(7)}${'<=2m'.padLeft(9)}   note',
          );
    report.writeln('  ${'-' * 74}');

    final exactMethods = <int>[];
    for (final rawMethod in fixture['methods'] as List<dynamic>) {
      final method = rawMethod as Map<String, dynamic>;
      final id = method['id'] as int;
      final result = measure(id);
      exactMethods.add(id);

      report.writeln(
        '  ${id.toString().padLeft(3)}  '
        '${(method['name'] as String).padRight(34).substring(0, 34)}'
        '${'${result.max}m'.padLeft(7)}'
        '${'${result.withinTwo.toStringAsFixed(1)}%'.padLeft(9)}',
      );
      for (final w in result.worst) {
        report.writeln('        $w');
      }
    }

    report.writeln('\n${'=' * 78}');
    // ignore: avoid_print
    print(report.toString());

    // Methods we claim to reproduce exactly must actually do so. Two minutes
    // is the bound established by the main validation for Asr; nothing else
    // is allowed to be worse.
    for (final id in exactMethods) {
      final result = measure(id);
      expect(
        result.max,
        lessThanOrEqualTo(2),
        reason:
            'method $id must match Aladhan within 2 minutes — '
            'got ${result.max}m. '
            '${result.worst.join('; ')}',
      );
    }
  });
}

String _fmt(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';

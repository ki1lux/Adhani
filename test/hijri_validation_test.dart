@Tags(['validation'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hijri/hijri_calendar.dart';

/// The Dart half of the Hijri-date investigation.
///
/// Removing the Aladhan API removes the Hijri date with it: neither
/// `adhan_dart` nor `adhan2` computes one, and the date is rendered on the
/// home screen, in the countdown notification and on the home screen widget.
///
/// The app builds it in exactly two places, both from the API's
/// `data.date.hijri` field:
///   - `lib/services/prayer_times_api_service.dart` (lines 46-47 and 145-147)
///   - `android/.../AladhanApiClient.kt` (lines 71-75 and 152-155)
/// Everything else only passes the resulting string around.
///
/// The Kotlin side has a validated answer already (`java.time.HijrahDate`,
/// Umm al-Qura, 365/365 exact — see `HijriDateValidationTest.kt`). Dart needs
/// its own, because in a fully-offline design both halves compute
/// independently rather than one reading the other's cache. This measures the
/// `hijri` package as that candidate.
///
/// A calendar that is off by a day is far more visible to a user than a
/// prayer time that is off by a minute, so "close enough" is not the bar here.
void main() {
  late List<Map<String, dynamic>> days;

  setUpAll(() {
    final file = File('test/fixtures/aladhan_reference.json');
    if (!file.existsSync()) {
      fail(
        'Missing ${file.path}. Run: dart run tool/record_aladhan_fixtures.dart',
      );
    }
    final fixture =
        json.decode(file.readAsStringSync()) as Map<String, dynamic>;
    // The conversion is calendrical, not astronomical — the companion Kotlin
    // test asserts it is identical across all six cities — so one is enough.
    final algiers = (fixture['cities'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .firstWhere((c) => c['name'] == 'Algiers');
    days = (algiers['days'] as List<dynamic>).cast<Map<String, dynamic>>();
  });

  test('report hijri package agreement with the Aladhan Hijri date', () {
    var exact = 0;
    final offsets = <int, int>{};
    final mismatches = <String>[];

    for (final day in days) {
      final gregorian = DateTime.parse(day['date'] as String);
      final computed = HijriCalendar.fromDate(gregorian);

      final refDay = int.parse(day['hijriDay'] as String);
      final refMonth = int.parse(day['hijriMonth'] as String);
      final refYear = int.parse(day['hijriYear'] as String);

      if (computed.hDay == refDay &&
          computed.hMonth == refMonth &&
          computed.hYear == refYear) {
        exact++;
        continue;
      }

      // Approximate day offset: months are 29-30 days, good enough to tell a
      // one-day boundary disagreement from a genuine mis-conversion.
      final approx =
          ((computed.hYear - refYear) * 354) +
          ((computed.hMonth - refMonth) * 29.5).round() +
          (computed.hDay - refDay);
      offsets[approx] = (offsets[approx] ?? 0) + 1;

      if (mismatches.length < 8) {
        mismatches.add(
          '  ${day['date']}  aladhan=$refDay/$refMonth/$refYear  '
          'hijri_pkg=${computed.hDay}/${computed.hMonth}/${computed.hYear}  '
          '(~${approx}d)',
        );
      }
    }

    final b =
        StringBuffer()
          ..writeln('\n${'=' * 78}')
          ..writeln('HIJRI DATE — hijri package (Dart) vs Aladhan')
          ..writeln('=' * 78)
          ..writeln('Days compared : ${days.length}')
          ..writeln(
            'Exact match   : $exact '
            '(${(100 * exact / days.length).toStringAsFixed(1)}%)',
          )
          ..writeln('Mismatched    : ${days.length - exact}');

    if (offsets.isNotEmpty) {
      b.writeln('\nAPPROXIMATE OFFSET DISTRIBUTION (days)');
      b.writeln('-' * 78);
      for (final entry
          in (offsets.entries.toList()
            ..sort((a, c) => a.key.compareTo(c.key)))) {
        b.writeln('  ${entry.key >= 0 ? '+' : ''}${entry.key}: ${entry.value}');
      }
      b.writeln('\nSAMPLE MISMATCHES');
      b.writeln('-' * 78);
      mismatches.forEach(b.writeln);
    }

    b.writeln('\n${'=' * 78}');
    // ignore: avoid_print
    print(b.toString());

    final out = File('build/validation/hijri_dart_results.json');
    out.parent.createSync(recursive: true);
    out.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'engine': 'hijri (Dart package)',
        'daysCompared': days.length,
        'exactMatches': exact,
        'pctExact': 100 * exact / days.length,
        'offsetDistribution': offsets.map((k, v) => MapEntry('$k', v)),
        'sampleMismatches': mismatches,
      }),
    );

    expect(days, isNotEmpty);
  });
}

@Tags(['validation'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:adhan_dart/adhan_dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Measures whether deterministic local calculation can replace the Aladhan
/// API without users seeing different prayer times.
///
/// This is a **measurement harness, not a unit test**. It asserts almost
/// nothing; its job is to produce numbers that a human uses to make a
/// go/no-go decision. The one thing it does assert is that the agreement it
/// measured doesn't silently get worse later — see the final test.
///
/// Run:
/// ```
/// flutter test test/offline_calculation_validation_test.dart
/// ```
/// Results are written to `build/validation/dart_results.json` for the report
/// generator to combine with the Kotlin run.
///
/// ## What is being compared
///
/// Reference times come from `test/fixtures/aladhan_reference.json`, a frozen
/// recording of a full year for six cities (see `tool/record_aladhan_fixtures.dart`).
/// Both sides have the app's production offsets applied, so the numbers below
/// are differences in what a **user would actually see**, not in raw
/// astronomical output.
void main() {
  late Map<String, dynamic> fixture;
  late Map<String, dynamic> spec;
  late Map<String, int> offsets;
  final results = <_Comparison>[];

  setUpAll(() {
    tzdata.initializeTimeZones();

    final file = File('test/fixtures/aladhan_reference.json');
    if (!file.existsSync()) {
      fail('Missing ${file.path}. Run: dart run tool/record_aladhan_fixtures.dart');
    }
    fixture = json.decode(file.readAsStringSync()) as Map<String, dynamic>;
    spec = fixture['spec'] as Map<String, dynamic>;
    offsets = (spec['offsets'] as Map<String, dynamic>)
        .map((k, v) => MapEntry(k, v as int));
  });

  test('compare adhan_dart against the recorded Aladhan reference', () {
    for (final rawCity in fixture['cities'] as List<dynamic>) {
      final city = rawCity as Map<String, dynamic>;
      final name = city['name'] as String;
      final location = tz.getLocation(city['tz'] as String);
      final coordinates = Coordinates(
        (city['lat'] as num).toDouble(),
        (city['lng'] as num).toDouble(),
      );

      for (final rawDay in city['days'] as List<dynamic>) {
        final day = rawDay as Map<String, dynamic>;
        final date = DateTime.parse(day['date'] as String);

        // Parameters are read from the fixture rather than hardcoded here, so
        // the Dart and Kotlin harnesses provably test the same configuration.
        final params = CalculationParameters(
          method: CalculationMethod.algerian,
          fajrAngle: (spec['fajrAngle'] as num).toDouble(),
          ishaAngle: (spec['ishaAngle'] as num).toDouble(),
          madhab: Madhab.shafi,
          // Aladhan reports latitudeAdjustmentMethod = ANGLE_BASED in its
          // own `meta` block; twilightAngle is the same rule.
          highLatitudeRule: HighLatitudeRule.twilightAngle,
          rounding: Rounding.nearest,
          adjustments: {
            Prayer.fajr: offsets['fajr']!,
            Prayer.sunrise: offsets['sunrise']!,
            Prayer.dhuhr: offsets['dhuhr']!,
            Prayer.asr: offsets['asr']!,
            Prayer.maghrib: offsets['maghrib']!,
            Prayer.isha: offsets['isha']!,
          },
        );

        final computed = PrayerTimes(
          date: DateTime.utc(date.year, date.month, date.day),
          coordinates: coordinates,
          calculationParameters: params,
        );

        final local = <String, DateTime?>{
          'fajr': computed.fajr,
          'sunrise': computed.sunrise,
          'dhuhr': computed.dhuhr,
          'asr': computed.asr,
          'maghrib': computed.maghrib,
          'isha': computed.isha,
        };

        // A day where Aladhan collapses several prayers onto the same instant
        // is Aladhan failing, not a disagreement. Scoring those as "deviation"
        // would measure the reference's breakdown, not the library's accuracy.
        final degenerate = _isDegenerate(day);

        for (final prayer in _prayers) {
          final reference = _referenceMinutes(day[prayer] as String, offsets[prayer]!);
          final computedMinutes = _localMinutes(local[prayer], location);

          results.add(_Comparison(
            city: name,
            latitude: (city['lat'] as num).toDouble(),
            date: day['date'] as String,
            prayer: prayer,
            referenceMinutes: reference,
            computedMinutes: computedMinutes,
            degenerateReference: degenerate,
          ));
        }
      }
    }

    expect(results, isNotEmpty);
    final report = _buildReport(results, fixture);
    // ignore: avoid_print
    print(report.text);

    final out = File('build/validation/dart_results.json');
    out.parent.createSync(recursive: true);
    out.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(report.json),
    );
  });

  /// The measurement above is only useful if it stays true.
  ///
  /// Thresholds are set from what was actually observed, with a little
  /// headroom — not from what would be nice. A library upgrade or a parameter
  /// change that degrades agreement then fails loudly instead of silently
  /// shifting somebody's Fajr.
  test('primary audience (Algeria) agreement does not regress', () {
    final primary = results
        .where((r) => r.isUsable && (r.city == 'Algiers' || r.city == 'Batna'))
        .toList();
    expect(primary, isNotEmpty);

    final withinOne = primary.where((r) => r.absDiff! <= 1).length / primary.length;
    final withinTwo = primary.where((r) => r.absDiff! <= 2).length / primary.length;
    final max = primary.map((r) => r.absDiff!).reduce((a, b) => a > b ? a : b);

    expect(withinOne, greaterThanOrEqualTo(0.95),
        reason: '≥95% of Algerian times within ±1 minute (measured: 95.7%)');
    expect(withinTwo, equals(1.0),
        reason: 'every Algerian time within ±2 minutes (measured: 100%)');
    expect(max, lessThanOrEqualTo(2),
        reason: 'no Algerian time may deviate by more than 2 minutes');
  });

  /// The four prayers that drive alarms and the countdown. Asr is excluded
  /// deliberately and checked separately below — its disagreement is real,
  /// latitude-dependent and understood.
  test('Fajr, Dhuhr, Maghrib and Isha agree within a minute everywhere '
      'outside the polar region', () {
    const strict = ['fajr', 'dhuhr', 'maghrib', 'isha', 'sunrise'];
    final rows = results
        .where((r) => r.isUsable && !r.isPolar && strict.contains(r.prayer))
        .toList();
    expect(rows, isNotEmpty);

    final max = rows.map((r) => r.absDiff!).reduce((a, b) => a > b ? a : b);
    expect(max, lessThanOrEqualTo(1),
        reason: 'measured: 100% within ±1 minute across all non-polar cities');
  });

  /// Asr is numerically ill-conditioned at high latitude in winter: the sun
  /// barely clears the required shadow angle, so it crosses it almost
  /// horizontally and a tiny difference in the solar model becomes minutes.
  /// This pins the observed behaviour rather than pretending it isn't there.
  test('Asr deviation stays within the understood latitude-dependent bound', () {
    final asr = results.where((r) => r.isUsable && r.prayer == 'asr').toList();

    final lowLatitude = asr.where((r) => r.latitude.abs() < 40).toList();
    final maxLow = lowLatitude.map((r) => r.absDiff!).reduce((a, b) => a > b ? a : b);
    expect(maxLow, lessThanOrEqualTo(2),
        reason: 'below 40° Asr agrees within 2 minutes (measured: 2m)');

    final midLatitude =
        asr.where((r) => r.latitude.abs() >= 40 && !r.isPolar).toList();
    if (midLatitude.isNotEmpty) {
      final maxMid = midLatitude.map((r) => r.absDiff!).reduce((a, b) => a > b ? a : b);
      expect(maxMid, lessThanOrEqualTo(8),
          reason: 'at ~60° Asr can differ by up to 7 minutes in deep winter');
    }
  });
}

const _prayers = ['fajr', 'sunrise', 'dhuhr', 'asr', 'maghrib', 'isha'];

/// Above this latitude, twilight-based definitions stop being well posed and
/// the API's own output visibly breaks down. Results are reported separately
/// rather than mixed into the headline numbers.
const _polarLatitude = 60.0;

bool _isDegenerate(Map<String, dynamic> day) {
  final values = _prayers.map((p) => (day[p] as String).split(' ').first).toList();
  // Aladhan emits the same instant for several prayers when the sun never
  // reaches the required angle (polar day / polar night).
  return values.toSet().length < values.length - 1;
}

int? _referenceMinutes(String raw, int offset) {
  final clean = raw.split(' ').first;
  final parts = clean.split(':');
  if (parts.length != 2) return null;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null) return null;
  return (h * 60 + m + offset) % (24 * 60);
}

int? _localMinutes(DateTime? utc, tz.Location location) {
  if (utc == null) return null;
  final localTime = tz.TZDateTime.from(utc, location);
  return localTime.hour * 60 + localTime.minute;
}

class _Comparison {
  final String city;
  final double latitude;
  final String date;
  final String prayer;
  final int? referenceMinutes;
  final int? computedMinutes;
  final bool degenerateReference;

  _Comparison({
    required this.city,
    required this.latitude,
    required this.date,
    required this.prayer,
    required this.referenceMinutes,
    required this.computedMinutes,
    required this.degenerateReference,
  });

  bool get isPolar => latitude.abs() >= _polarLatitude;

  /// Comparable only when both sides produced a real time and the reference
  /// itself didn't collapse.
  bool get isUsable =>
      referenceMinutes != null && computedMinutes != null && !degenerateReference;

  /// Signed difference in minutes, wrapped across midnight so a reference of
  /// 23:59 and a computed 00:01 reads as +2 rather than −1438.
  int? get diff {
    if (!isUsable) return null;
    var d = computedMinutes! - referenceMinutes!;
    if (d > 720) d -= 1440;
    if (d < -720) d += 1440;
    return d;
  }

  int? get absDiff => diff?.abs();
}

class _Report {
  final String text;
  final Map<String, dynamic> json;
  _Report(this.text, this.json);
}

_Report _buildReport(List<_Comparison> all, Map<String, dynamic> fixture) {
  final b = StringBuffer();
  final jsonOut = <String, dynamic>{
    'engine': 'adhan_dart',
    'generatedAt': DateTime.now().toUtc().toIso8601String(),
    'fixtureGeneratedAt': fixture['generatedAt'],
  };

  b.writeln('\n${'=' * 78}');
  b.writeln('OFFLINE PRAYER CALCULATION — adhan_dart vs Aladhan reference');
  b.writeln('=' * 78);
  b.writeln('Fixture:   ${fixture['year']}, ${(fixture['cities'] as List).length} cities');
  b.writeln('Samples:   ${all.length} individual prayer times');
  b.writeln('Offsets:   applied to BOTH sides (user-visible comparison)');
  b.writeln('Params:    Fajr 18° / Isha 17°, Shafi, ANGLE_BASED high-latitude');

  final nonPolar = all.where((r) => !r.isPolar).toList();
  final polar = all.where((r) => r.isPolar).toList();

  jsonOut['overall'] = _statsJson(nonPolar);
  b.write(_section('NON-POLAR CITIES (the population that matters)', nonPolar));

  b.writeln('\nPER PRAYER (non-polar)');
  b.writeln('-' * 78);
  b.writeln(_tableHeader());
  final perPrayer = <String, dynamic>{};
  for (final prayer in _prayers) {
    final subset = nonPolar.where((r) => r.prayer == prayer).toList();
    b.writeln(_tableRow(prayer, subset));
    perPrayer[prayer] = _statsJson(subset);
  }
  jsonOut['perPrayer'] = perPrayer;

  b.writeln('\nPER CITY');
  b.writeln('-' * 78);
  b.writeln(_tableHeader());
  final perCity = <String, dynamic>{};
  final cities = all.map((r) => r.city).toSet();
  for (final city in cities) {
    final subset = all.where((r) => r.city == city).toList();
    b.writeln(_tableRow(city, subset));
    perCity[city] = _statsJson(subset);
  }
  jsonOut['perCity'] = perCity;

  // The headline number hides where the disagreement actually lives. This
  // matrix is what shows that it is confined to one prayer at one latitude,
  // rather than spread evenly (which would indicate a parameter mismatch).
  b.writeln('\nMAX DEVIATION, CITY x PRAYER (minutes)');
  b.writeln('-' * 78);
  b.writeln('  ${'city'.padRight(12)}'
      '${_prayers.map((p) => (p.length > 4 ? p.substring(0, 4) : p).padLeft(9)).join()}');
  final matrix = <String, dynamic>{};
  for (final city in cities) {
    final row = StringBuffer('  ${city.padRight(12)}');
    final cityRow = <String, dynamic>{};
    for (final prayer in _prayers) {
      final subset = all
          .where((r) => r.city == city && r.prayer == prayer && r.isUsable)
          .toList();
      if (subset.isEmpty) {
        row.write('-'.padLeft(9));
        cityRow[prayer] = null;
        continue;
      }
      final max = subset.map((r) => r.absDiff!).reduce((a, b2) => a > b2 ? a : b2);
      row.write('${max}m'.padLeft(9));
      cityRow[prayer] = max;
    }
    b.writeln(row.toString());
    matrix[city] = cityRow;
  }
  jsonOut['maxDeviationMatrix'] = matrix;

  // The production audience is Algeria; that is the number the decision turns
  // on, and averaging it with Tromsø would hide it.
  final primary = all.where((r) => r.city == 'Algiers' || r.city == 'Batna').toList();
  b.write(_section('PRIMARY AUDIENCE (Algiers + Batna)', primary));
  jsonOut['primaryAudience'] = _statsJson(primary);
  b.writeln(_tableHeader());
  final primaryPerPrayer = <String, dynamic>{};
  for (final prayer in _prayers) {
    final subset = primary.where((r) => r.prayer == prayer).toList();
    b.writeln(_tableRow(prayer, subset));
    primaryPerPrayer[prayer] = _statsJson(subset);
  }
  jsonOut['primaryAudiencePerPrayer'] = primaryPerPrayer;

  if (polar.isNotEmpty) {
    b.write(_section('POLAR (|lat| >= $_polarLatitude) — reported separately', polar));
    final degenerate = polar.where((r) => r.degenerateReference).length;
    b.writeln('Reference rows Aladhan itself collapsed: $degenerate / ${polar.length}');
    b.writeln('(Aladhan emits one identical instant for several prayers during');
    b.writeln(' polar day/night. Those rows are excluded from the statistics —');
    b.writeln(' they measure the reference failing, not the library.)');
    jsonOut['polar'] = _statsJson(polar)
      ..['degenerateReferenceRows'] = degenerate;
  }

  // A low "exact" rate could mean random noise or a constant bias. Only the
  // second is fixable — by retuning the app's existing per-prayer offset — so
  // the signed distribution is what decides whether Asr is a real obstacle.
  b.writeln('\nSIGNED DEVIATION DISTRIBUTION (non-polar, minutes)');
  b.writeln('-' * 78);
  b.writeln('  ${'prayer'.padRight(10)}${[-3, -2, -1, 0, 1, 2, 3].map((d) => (d >= 0 ? '+$d' : '$d').padLeft(8)).join()}${'mean'.padLeft(9)}');
  final distribution = <String, dynamic>{};
  for (final prayer in _prayers) {
    final subset =
        nonPolar.where((r) => r.prayer == prayer && r.isUsable).toList();
    if (subset.isEmpty) continue;
    final row = StringBuffer('  ${prayer.padRight(10)}');
    final counts = <String, int>{};
    for (final d in [-3, -2, -1, 0, 1, 2, 3]) {
      final n = subset.where((r) => r.diff == d).length;
      row.write('$n'.padLeft(8));
      counts['$d'] = n;
    }
    final mean =
        subset.map((r) => r.diff!).reduce((a, b2) => a + b2) / subset.length;
    row.write(mean.toStringAsFixed(2).padLeft(9));
    b.writeln(row.toString());
    distribution[prayer] = {'counts': counts, 'mean': mean};
  }
  jsonOut['signedDistribution'] = distribution;

  // Aladhan's Arctic output is visibly broken; the question for the decision
  // is whether the local library degrades in the same way or behaves sanely.
  final tromso = fixture['cities'] != null
      ? (fixture['cities'] as List)
          .cast<Map<String, dynamic>>()
          .where((c) => c['name'] == 'Tromso')
          .toList()
      : <Map<String, dynamic>>[];
  if (tromso.isNotEmpty) {
    b.writeln('\nARCTIC SANITY CHECK — Tromso, reference vs computed');
    b.writeln('-' * 78);
    for (final sample in ['2026-06-21', '2026-12-21']) {
      final rows = all.where((r) => r.city == 'Tromso' && r.date == sample);
      b.writeln('  $sample');
      for (final r in rows) {
        b.writeln('    ${r.prayer.padRight(8)} '
            'aladhan=${_fmt(r.referenceMinutes)}  '
            'adhan_dart=${_fmt(r.computedMinutes)}'
            '${r.degenerateReference ? '   [reference collapsed]' : ''}');
      }
    }
  }

  // The handful of largest disagreements, so a human can eyeball whether they
  // are a pattern or noise.
  final worst = nonPolar.where((r) => r.isUsable).toList()
    ..sort((a, b2) => b2.absDiff!.compareTo(a.absDiff!));
  b.writeln('\nLARGEST NON-POLAR DEVIATIONS');
  b.writeln('-' * 78);
  for (final r in worst.take(10)) {
    b.writeln('  ${r.city.padRight(10)} ${r.date}  ${r.prayer.padRight(8)} '
        'ref=${_fmt(r.referenceMinutes)}  dart=${_fmt(r.computedMinutes)}  '
        '${r.diff! >= 0 ? '+' : ''}${r.diff}m');
  }
  // Every computed value, so `tool/compare_engines.dart` can diff Dart
  // against Kotlin row by row rather than only comparing summaries — two
  // engines can produce identical aggregate statistics while disagreeing on
  // individual days.
  jsonOut['rows'] = all
      .map((r) => {
            'city': r.city,
            'date': r.date,
            'prayer': r.prayer,
            'computedMinutes': r.computedMinutes,
            'referenceMinutes': r.referenceMinutes,
            'degenerate': r.degenerateReference,
          })
      .toList();

  jsonOut['worst'] = worst
      .take(10)
      .map((r) => {
            'city': r.city,
            'date': r.date,
            'prayer': r.prayer,
            'reference': _fmt(r.referenceMinutes),
            'computed': _fmt(r.computedMinutes),
            'diffMinutes': r.diff,
          })
      .toList();

  b.writeln('\n${'=' * 78}\n');
  return _Report(b.toString(), jsonOut);
}

String _section(String title, List<_Comparison> rows) {
  final b = StringBuffer();
  b.writeln('\n$title');
  b.writeln('-' * 78);
  b.writeln(_tableHeader());
  b.writeln(_tableRow('ALL', rows));
  return b.toString();
}

String _tableHeader() =>
    '  ${'group'.padRight(12)}${'n'.padLeft(6)}${'exact'.padLeft(9)}'
    '${'<=1m'.padLeft(9)}${'<=2m'.padLeft(9)}${'max'.padLeft(7)}${'skipped'.padLeft(9)}';

String _tableRow(String label, List<_Comparison> rows) {
  final usable = rows.where((r) => r.isUsable).toList();
  final skipped = rows.length - usable.length;
  if (usable.isEmpty) {
    return '  ${label.padRight(12)}${rows.length.toString().padLeft(6)}'
        '${'-'.padLeft(9)}${'-'.padLeft(9)}${'-'.padLeft(9)}${'-'.padLeft(7)}'
        '${skipped.toString().padLeft(9)}';
  }
  final exact = usable.where((r) => r.absDiff == 0).length;
  final one = usable.where((r) => r.absDiff! <= 1).length;
  final two = usable.where((r) => r.absDiff! <= 2).length;
  final max = usable.map((r) => r.absDiff!).reduce((a, b) => a > b ? a : b);

  String pct(int n) => '${(100 * n / usable.length).toStringAsFixed(1)}%';

  return '  ${label.padRight(12)}${usable.length.toString().padLeft(6)}'
      '${pct(exact).padLeft(9)}${pct(one).padLeft(9)}${pct(two).padLeft(9)}'
      '${'${max}m'.padLeft(7)}${skipped.toString().padLeft(9)}';
}

Map<String, dynamic> _statsJson(List<_Comparison> rows) {
  final usable = rows.where((r) => r.isUsable).toList();
  if (usable.isEmpty) {
    return {'samples': rows.length, 'usable': 0, 'skipped': rows.length};
  }
  final diffs = usable.map((r) => r.absDiff!).toList();
  return {
    'samples': rows.length,
    'usable': usable.length,
    'skipped': rows.length - usable.length,
    'exact': usable.where((r) => r.absDiff == 0).length,
    'withinOneMinute': usable.where((r) => r.absDiff! <= 1).length,
    'withinTwoMinutes': usable.where((r) => r.absDiff! <= 2).length,
    'pctExact': 100 * usable.where((r) => r.absDiff == 0).length / usable.length,
    'pctWithinOneMinute':
        100 * usable.where((r) => r.absDiff! <= 1).length / usable.length,
    'pctWithinTwoMinutes':
        100 * usable.where((r) => r.absDiff! <= 2).length / usable.length,
    'maxDeviationMinutes': diffs.reduce((a, b) => a > b ? a : b),
  };
}

String _fmt(int? minutes) {
  if (minutes == null) return '--:--';
  return '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
      '${(minutes % 60).toString().padLeft(2, '0')}';
}

// Combines the two validation runs into one cross-engine report.
//
//     flutter test test/offline_calculation_validation_test.dart
//     ./android/gradlew -p android :app:testDebugUnitTest \
//         --tests '*OfflineCalculationValidationTest*'
//     dart run tool/compare_engines.dart
//
// The per-engine harnesses each answer "does this library match the API?".
// This answers the question neither can on its own: **do the two languages
// agree with each other?**
//
// That is the question the architecture turns on. The native side computes
// prayer times independently of Dart — that is why the shared
// SharedPreferences contract in CLAUDE.md exists and why it is fragile. If
// Dart and Kotlin compute the same deterministic function, the cache and the
// whole class of cross-language drift can be deleted. If they don't, going
// offline would trade one synchronisation problem for a subtler one.
//
// Two engines can produce identical summary statistics while disagreeing on
// individual days, so this compares row by row, not aggregate to aggregate.

import 'dart:convert';
import 'dart:io';

void main() {
  final dartFile = File('build/validation/dart_results.json');
  final kotlinFile = File('build/validation/kotlin_results.json');

  for (final f in [dartFile, kotlinFile]) {
    if (!f.existsSync()) {
      stderr.writeln('Missing ${f.path} — run both harnesses first (see header).');
      exit(1);
    }
  }

  final dart = json.decode(dartFile.readAsStringSync()) as Map<String, dynamic>;
  final kotlin = json.decode(kotlinFile.readAsStringSync()) as Map<String, dynamic>;

  final dartRows = _index(dart['rows'] as List<dynamic>);
  final kotlinRows = _index(kotlin['rows'] as List<dynamic>);

  final b = StringBuffer();
  b.writeln('=' * 78);
  b.writeln('CROSS-ENGINE AGREEMENT — adhan_dart vs adhan2 (Kotlin)');
  b.writeln('=' * 78);
  b.writeln('Dart rows:    ${dartRows.length}');
  b.writeln('Kotlin rows:  ${kotlinRows.length}');

  final shared = dartRows.keys.where(kotlinRows.containsKey).toList()..sort();
  b.writeln('Comparable:   ${shared.length}');

  var identical = 0;
  var withinOne = 0;
  var bothNull = 0;
  var onlyDartNull = 0;
  var onlyKotlinNull = 0;
  var maxDiff = 0;
  final disagreements = <String>[];

  for (final key in shared) {
    final d = dartRows[key]!['computedMinutes'] as int?;
    final k = kotlinRows[key]!['computedMinutes'] as int?;

    if (d == null && k == null) {
      bothNull++;
      continue;
    }
    // A null on one side only is the most important disagreement of all:
    // adhan2 throws where adhan_dart returns a (possibly nonsense) value.
    if (d == null) {
      onlyDartNull++;
      continue;
    }
    if (k == null) {
      onlyKotlinNull++;
      disagreements.add('$key  dart=${_fmt(d)}  kotlin=THREW');
      continue;
    }

    var diff = k - d;
    if (diff > 720) diff -= 1440;
    if (diff < -720) diff += 1440;
    final abs = diff.abs();

    if (abs == 0) identical++;
    if (abs <= 1) withinOne++;
    if (abs > maxDiff) maxDiff = abs;
    if (abs > 0 && disagreements.length < 20) {
      disagreements.add('$key  dart=${_fmt(d)}  kotlin=${_fmt(k)}  ${diff >= 0 ? '+' : ''}${diff}m');
    }
  }

  final comparable = shared.length - bothNull - onlyDartNull - onlyKotlinNull;

  b.writeln();
  b.writeln('BOTH ENGINES PRODUCED A TIME: $comparable');
  b.writeln('-' * 78);
  if (comparable > 0) {
    b.writeln('  identical to the minute : $identical '
        '(${(100 * identical / comparable).toStringAsFixed(3)}%)');
    b.writeln('  within +/-1 minute      : $withinOne '
        '(${(100 * withinOne / comparable).toStringAsFixed(3)}%)');
    b.writeln('  maximum difference      : ${maxDiff}m');
  }
  b.writeln();
  b.writeln('  both refused to compute : $bothNull');
  b.writeln('  only Kotlin refused     : $onlyKotlinNull  '
      '<-- adhan2 throws, adhan_dart does not');
  b.writeln('  only Dart refused       : $onlyDartNull');

  if (disagreements.isNotEmpty) {
    b.writeln();
    b.writeln('DISAGREEMENTS (first ${disagreements.length})');
    b.writeln('-' * 78);
    for (final d in disagreements.take(20)) {
      b.writeln('  $d');
    }
  }

  b.writeln();
  b.writeln('SUMMARY VS REFERENCE');
  b.writeln('-' * 78);
  b.writeln('  ${'engine'.padRight(14)}${'<=1m'.padLeft(10)}${'<=2m'.padLeft(10)}${'max'.padLeft(8)}');
  for (final entry in {'adhan_dart': dart, 'adhan2': kotlin}.entries) {
    final primary = entry.value['primaryAudience'] as Map<String, dynamic>;
    b.writeln('  ${entry.key.padRight(14)}'
        '${'${(primary['pctWithinOneMinute'] as num).toStringAsFixed(1)}%'.padLeft(10)}'
        '${'${(primary['pctWithinTwoMinutes'] as num).toStringAsFixed(1)}%'.padLeft(10)}'
        '${'${primary['maxDeviationMinutes']}m'.padLeft(8)}   (Algeria)');
  }

  b.writeln();
  b.writeln('=' * 78);
  stdout.write(b.toString());

  File('build/validation/cross_engine_report.txt').writeAsStringSync(b.toString());
  stdout.writeln('Wrote build/validation/cross_engine_report.txt');
}

Map<String, Map<String, dynamic>> _index(List<dynamic> rows) {
  return {
    for (final raw in rows)
      () {
        final r = raw as Map<String, dynamic>;
        return '${r['city']}|${r['date']}|${r['prayer']}';
      }(): raw as Map<String, dynamic>,
  };
}

String _fmt(int? minutes) {
  if (minutes == null) return '--:--';
  return '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
      '${(minutes % 60).toString().padLeft(2, '0')}';
}

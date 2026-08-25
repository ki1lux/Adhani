import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myadhan/view/CompassCalibrationHint.dart';

/// Layout regression tests.
///
/// This widget has broken `QiblaScreen` twice, both times in ways only a real
/// layout pass reveals: an infinite-width placeholder inside a `FittedBox`
/// (which asserts on a non-finite transform and blanks the whole screen), and
/// an unwrapped `Text` in a `Row` (which overflows instead of wrapping).
/// `flutter analyze` cannot see either. These render it at real widths so they
/// cannot come back.
void main() {
  Widget harness(Widget child, {double width = 360}) {
    return MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(width: width, child: child),
        ),
      ),
    );
  }

  /// Overflow is reported through the error reporter rather than by throwing,
  /// so it has to be captured deliberately — otherwise the test passes with a
  /// yellow-and-black banner nobody sees.
  Future<List<FlutterErrorDetails>> renderCapturingErrors(
    WidgetTester tester,
    Widget widget,
  ) async {
    final errors = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = errors.add;
    try {
      await tester.pumpWidget(widget);
      await tester.pumpAndSettle();
    } finally {
      FlutterError.onError = previous;
    }
    return errors;
  }

  group('visible', () {
    // 320 is the narrowest phone still in circulation; 240 is narrower than
    // anything real, included because it is where wrapping bugs show first.
    for (final width in <double>[240, 320, 360, 412, 800]) {
      testWidgets('lays out without overflow at ${width}px', (tester) async {
        final errors = await renderCapturingErrors(
          tester,
          harness(const CompassCalibrationHint(visible: true), width: width),
        );

        expect(
          errors.where((e) => e.toString().contains('overflowed')),
          isEmpty,
          reason: 'the hint overflowed at ${width}px',
        );
        expect(find.byType(CompassCalibrationHint), findsOneWidget);
      });
    }

    testWidgets('shows the calibration instruction', (tester) async {
      await tester.pumpWidget(
        harness(const CompassCalibrationHint(visible: true)),
      );
      expect(find.textContaining('حرّك هاتفك'), findsOneWidget);
    });
  });

  group('hidden', () {
    testWidgets('collapses to nothing', (tester) async {
      await tester.pumpWidget(
        harness(const CompassCalibrationHint(visible: false)),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('حرّك هاتفك'), findsNothing);
      expect(
        tester.getSize(find.byType(CompassCalibrationHint)).height,
        0,
        reason: 'a collapsed hint must not reserve vertical space',
      );
    });

    testWidgets('takes no width when its parent is unbounded', (tester) async {
      // The exact shape of the crash: inside a FittedBox the child is given
      // unbounded constraints, and an infinite-width placeholder there makes
      // the computed scale non-finite, which asserts and destroys the subtree.
      final errors = await renderCapturingErrors(
        tester,
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    SizedBox(width: 200, height: 100),
                    CompassCalibrationHint(visible: false),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      expect(errors, isEmpty, reason: errors.join('\n'));
    });
  });
}

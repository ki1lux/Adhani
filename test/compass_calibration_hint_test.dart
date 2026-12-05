import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myadhan/view/CompassCalibrationHint.dart';

/// Layout and content regression tests.
///
/// This widget has broken `QiblaScreen` twice, both times in ways only a real
/// layout pass reveals: an infinite-width placeholder inside a `FittedBox`
/// (which asserts on a non-finite transform and blanks the whole screen), and
/// an unwrapped `Text` in a `Row` (which overflows instead of wrapping).
/// `flutter analyze` cannot see either.
void main() {
  Widget harness(Widget child, {double width = 360}) {
    return MaterialApp(
      home: Scaffold(body: Center(child: SizedBox(width: width, child: child))),
    );
  }

  /// Overflow is reported through the error reporter rather than by throwing,
  /// so it has to be captured deliberately — otherwise the test passes while a
  /// yellow-and-black banner nobody sees fills the screen.
  Future<List<FlutterErrorDetails>> renderCapturingErrors(
    WidgetTester tester,
    Widget widget,
  ) async {
    final errors = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = errors.add;
    try {
      await tester.pumpWidget(widget);
      // pump rather than pumpAndSettle: the in-progress state holds a
      // CircularProgressIndicator, which never settles.
      await tester.pump(const Duration(milliseconds: 400));
    } finally {
      FlutterError.onError = previous;
    }
    return errors;
  }

  group('layout', () {
    // 320 is the narrowest phone still in circulation; 240 is narrower than
    // anything real, included because wrapping bugs show there first.
    for (final width in <double>[240, 320, 360, 412, 800]) {
      for (final state in CompassCalibrationState.values) {
        testWidgets('${state.name} lays out without overflow at ${width}px', (
          tester,
        ) async {
          final errors = await renderCapturingErrors(
            tester,
            harness(CompassCalibrationHint(state: state), width: width),
          );

          expect(
            errors.where((e) => e.toString().contains('overflowed')),
            isEmpty,
            reason: '${state.name} overflowed at ${width}px',
          );
        });
      }
    }

    testWidgets('takes no space at all when ok', (tester) async {
      await tester.pumpWidget(
        harness(
          const CompassCalibrationHint(state: CompassCalibrationState.ok),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getSize(find.byType(CompassCalibrationHint)).height,
        0,
        reason: 'a healthy compass must not reserve vertical space',
      );
    });

    testWidgets('survives an unbounded parent', (tester) async {
      // The exact shape of the crash: inside a FittedBox the child gets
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
                    CompassCalibrationHint(state: CompassCalibrationState.ok),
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

  group('what each state tells the user', () {
    testWidgets('needed asks for the motion', (tester) async {
      await tester.pumpWidget(
        harness(
          const CompassCalibrationHint(state: CompassCalibrationState.needed),
        ),
      );
      expect(find.textContaining('حرّك هاتفك'), findsOneWidget);
      // No spinner: nothing is under way yet.
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('inProgress acknowledges the motion and shows a spinner', (
      tester,
    ) async {
      await tester.pumpWidget(
        harness(
          const CompassCalibrationHint(
            state: CompassCalibrationState.inProgress,
          ),
        ),
      );
      await tester.pump();

      // The acknowledgement that was missing — the user can see the app
      // noticed them moving the phone.
      expect(find.textContaining('جارٍ المعايرة'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('calibrated confirms success', (tester) async {
      await tester.pumpWidget(
        harness(
          const CompassCalibrationHint(
            state: CompassCalibrationState.calibrated,
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('تمت معايرة'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    });

    testWidgets('ok says nothing', (tester) async {
      await tester.pumpWidget(
        harness(
          const CompassCalibrationHint(state: CompassCalibrationState.ok),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Text), findsNothing);
    });
  });
}

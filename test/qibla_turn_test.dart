import 'package:flutter_test/flutter_test.dart';
import 'package:myadhan/view/QiblaScreen.dart';

/// Pins the turn instruction to flutter_qiblah's angle convention.
///
/// The plugin reports `qiblah = heading + (360 − bearing)` — the angle from
/// where the phone points round to the Kaaba, measured anticlockwise — and the
/// Kaaba marker is drawn at `−qiblah`. The instruction used to treat `qiblah`
/// as a clockwise angle, so it told people to turn the opposite way to the
/// marker on the same screen.
void main() {
  /// What the plugin emits for a phone facing [heading] at a place whose
  /// Qibla bearing is [bearing] (both clockwise from north).
  double pluginQiblah(double heading, double bearing) =>
      (heading + (360 - bearing)) % 360;

  // Algiers: the Qibla bears ~105° from north.
  const algiers = 105.0;

  test('facing north-east of the Qibla bearing, turn right', () {
    // Facing 38°, the Kaaba is 67° clockwise — this exact case read
    // «أدر يسارًا 67°» before the fix.
    final turn = qiblaTurn(pluginQiblah(38, algiers));
    expect(turn.turnRight, isTrue);
    expect(turn.degrees, 67);
  });

  test('facing past the Qibla bearing, turn left', () {
    final turn = qiblaTurn(pluginQiblah(200, algiers));
    expect(turn.turnRight, isFalse);
    expect(turn.degrees, 95);
  });

  test('facing it, there is nothing to turn', () {
    expect(qiblaTurn(pluginQiblah(algiers, algiers)).degrees, 0);
  });

  test('always the short way round', () {
    for (var heading = 0.0; heading < 360; heading += 7) {
      final turn = qiblaTurn(pluginQiblah(heading, algiers));
      expect(turn.degrees, inInclusiveRange(0, 180));

      // Turning by the instruction lands on the Qibla bearing.
      final signed = turn.turnRight ? turn.degrees : -turn.degrees;
      final landed = (heading + signed) % 360;
      expect(
        (landed - algiers).abs() % 360,
        anyOf(lessThanOrEqualTo(1), greaterThanOrEqualTo(359)),
        reason: 'facing $heading°, the instruction did not lead to $algiers°',
      );
    }
  });
}

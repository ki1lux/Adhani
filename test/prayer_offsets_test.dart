import 'package:flutter_test/flutter_test.dart';
import 'package:myadhan/services/prayer_calculator.dart';
import 'package:myadhan/services/prayer_offsets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The user's per-prayer corrections (Settings → "تعديل المواقيت يدويًا").
/// `PrayerUserOffsetsTest.kt` holds the native side to the same behaviour.
void main() {
  const calc = PrayerCalculator();
  final date = DateTime(2026, 12, 2);

  // Batna, where a mosque's Mawaqit screen read Asr 15:06 and Isha 18:49
  // against the app's 15:05 and 18:50.
  const lat = 35.5559, lng = 6.1741;

  test('each prayer moves by exactly its own correction', () {
    final base = calc.compute(latitude: lat, longitude: lng, date: date);
    final moved = calc.compute(
      latitude: lat,
      longitude: lng,
      date: date,
      userOffsets: const {1: 2, 2: 0, 3: 1, 4: -3, 5: -1},
    );

    expect(moved.fajer.difference(base.fajer), const Duration(minutes: 2));
    expect(moved.dhuhr.difference(base.dhuhr), Duration.zero);
    expect(moved.asr.difference(base.asr), const Duration(minutes: 1));
    expect(moved.maghrib.difference(base.maghrib), const Duration(minutes: -3));
    expect(moved.isha.difference(base.isha), const Duration(minutes: -1));
  });

  test('no corrections means the calculated times, unchanged', () {
    final base = calc.compute(latitude: lat, longitude: lng, date: date);
    final none = calc.compute(
      latitude: lat,
      longitude: lng,
      date: date,
      userOffsets: const {},
    );
    expect(none.asr, base.asr);
    expect(none.isha, base.isha);
  });

  test('a correction is capped at ±30 minutes', () {
    final base = calc.compute(latitude: lat, longitude: lng, date: date);
    final moved = calc.compute(
      latitude: lat,
      longitude: lng,
      date: date,
      userOffsets: const {1: 500, 5: -500},
    );
    expect(moved.fajer.difference(base.fajer), const Duration(minutes: 30));
    expect(moved.isha.difference(base.isha), const Duration(minutes: -30));
  });

  test('corrections round-trip through the shared preferences', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await PrayerOffsets.write(prefs, const {3: 1, 5: -1});
    expect(PrayerOffsets.read(prefs), {1: 0, 2: 0, 3: 1, 4: 0, 5: -1});
    // The key the native side reads, as `flutter.prayer_offset_3`.
    expect(prefs.getInt('prayer_offset_3'), 1);

    // Back to zero removes the key rather than storing a 0.
    await PrayerOffsets.write(prefs, const {});
    expect(prefs.containsKey('prayer_offset_3'), isFalse);
    expect(prefs.containsKey('prayer_offset_5'), isFalse);
  });
}

import 'package:shared_preferences/shared_preferences.dart';

/// The user's own correction to each prayer time, in minutes — set in
/// Settings → "تعديل المواقيت" so the app can match their local mosque, which
/// often differs from the calculated time by a minute or two.
///
/// Stored per prayer id (1..5 = Fajr..Isha) as `prayer_offset_{id}`. The
/// native side reads the same keys (`PrayerSchedule.userOffsets`), and both
/// calculators apply them, so the screens, the alarms, the countdown
/// notification and the widget all move together. Keep the key name and
/// [max] in step with `PrayerSchedule.kt` / `PrayerCalculator.MAX_USER_OFFSET`.
class PrayerOffsets {
  const PrayerOffsets._();

  /// Largest correction either way.
  static const int max = 30;

  static String key(int prayerId) => 'prayer_offset_$prayerId';

  /// The stored corrections, by prayer id. Missing ids mean 0.
  static Map<int, int> read(SharedPreferences prefs) => {
    for (var id = 1; id <= 5; id++) id: clamp(prefs.getInt(key(id)) ?? 0),
  };

  static Future<void> write(
    SharedPreferences prefs,
    Map<int, int> offsets,
  ) async {
    for (var id = 1; id <= 5; id++) {
      final value = clamp(offsets[id] ?? 0);
      if (value == 0) {
        await prefs.remove(key(id));
      } else {
        await prefs.setInt(key(id), value);
      }
    }
  }

  static int clamp(int minutes) => minutes.clamp(-max, max);
}

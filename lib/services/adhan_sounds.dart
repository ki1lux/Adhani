/// The Adhan recordings the app ships, and the one place that knows which.
///
/// Each `id` is also the literal Android raw-resource name
/// (`android/app/src/main/res/raw/<id>.mp3`): `AdhanPlayer.getSoundResId` maps
/// it on the native side, and `RawResourceAndroidNotificationSound` reads it
/// directly in prayer_alarm_scheduler.dart's fallback path. A resource that
/// isn't there would make that fallback fail, so every stored sound name is
/// passed through [resolveAdhanSound] before use.
/// `test/adhan_sounds_test.dart` keeps this list and `res/raw` in step.
///
/// The recordings come from aladhan.com/download-adhans (Islamic Network);
/// see README's credits and PUBLISHING_RESEARCH.md.
///
/// PERSONAL BUILD (branch personal/full-ui): `adhan4` (Karl Jenkins, a
/// commercially released recording) and `adhan5` (from a TV channel) are
/// back. They were removed from the Play release over rights uncertainty —
/// don't merge this into a release branch.
library;

class AdhanSound {
  const AdhanSound(this.id, this.name);

  /// Raw-resource name, stored in `adhan_sound_<prayer>`.
  final String id;

  /// Reciter, as shown in the sound picker.
  final String name;
}

const String defaultAdhanSound = 'adhan1';

const List<AdhanSound> adhanSounds = [
  AdhanSound('adhan1', 'مشاري راشد العفاسي'),
  AdhanSound('adhan2', 'أحمد النفيس'),
  AdhanSound('adhan3', 'حافظ مصطفى أوزجان'),
  AdhanSound('adhan4', 'كارل جينكينز'),
  AdhanSound('adhan5', 'مشاري العفاسي — قناة وان دبي'),
  AdhanSound('adhan6', 'مشاري العفاسي — أذان آخر'),
  AdhanSound('adhan7', 'منصور الزهراني'),
];

/// [stored] if the app still ships it, otherwise the default recording.
String resolveAdhanSound(String? stored) {
  for (final sound in adhanSounds) {
    if (sound.id == stored) return stored!;
  }
  return defaultAdhanSound;
}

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
/// Both recordings are Asim Javed's adhan at a Friday prayer (17 May 2024),
/// released under CC0 1.0 on the Internet Archive by the account that
/// archives that mosque's ("ICR") services; see README's credits and
/// docs/evidence/rc2-audio/. `adhan8` is the first Friday adhan (full,
/// 3:15, trimmed after its last phrase), `adhan9` the second (1:15). The ids `adhan1`–`adhan7` belonged to
/// recordings removed over rights uncertainty and must never be reused for a
/// different voice: a stored old id resolves to [defaultAdhanSound] instead.
/// The native side keeps its own copy of the default in
/// `AdhanPlayer.DEFAULT_SOUND`; the test checks the two agree.
library;

class AdhanSound {
  const AdhanSound(this.id, this.name);

  /// Raw-resource name, stored in `adhan_sound_<prayer>`.
  final String id;

  /// Reciter, as shown in the sound picker.
  final String name;
}

const String defaultAdhanSound = 'adhan8';

const List<AdhanSound> adhanSounds = [
  AdhanSound('adhan8', 'عاصم جاويد'),
  AdhanSound('adhan9', 'عاصم جاويد — أذان قصير'),
];

/// [stored] if the app still ships it, otherwise the default recording.
String resolveAdhanSound(String? stored) {
  for (final sound in adhanSounds) {
    if (sound.id == stored) return stored!;
  }
  return defaultAdhanSound;
}

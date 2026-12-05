import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:myadhan/services/adhan_sounds.dart';

/// The sound picker's ids are Android raw-resource names, read directly by the
/// notification fallback. A list entry without its file, or a file the picker
/// can't reach, would only show up at prayer time — so check both directions.
void main() {
  final rawDir = Directory('android/app/src/main/res/raw');
  final shipped = rawDir
      .listSync()
      .whereType<File>()
      .map((f) => f.uri.pathSegments.last)
      .where((name) => name.endsWith('.mp3'))
      .map((name) => name.substring(0, name.length - 4))
      .toSet();

  test('every listed recording is shipped in res/raw', () {
    for (final sound in adhanSounds) {
      expect(shipped, contains(sound.id), reason: '${sound.id}.mp3 missing');
    }
  });

  test('every shipped recording is listed', () {
    expect(shipped, adhanSounds.map((s) => s.id).toSet());
  });

  // adhan1–adhan7 were the Islamic Network recordings (adhan4/5 dropped
  // before RC1, the rest replaced in RC2). Their ids must stay retired, so a
  // stored old choice falls back instead of silently becoming another voice.
  test('the retired recordings are gone and resolve to the default', () {
    for (final removed in [
      'adhan1', 'adhan2', 'adhan3', 'adhan4', 'adhan5', 'adhan6', 'adhan7',
    ]) {
      expect(shipped, isNot(contains(removed)));
      expect(resolveAdhanSound(removed), defaultAdhanSound);
    }
  });

  test('a shipped choice is kept; nothing or garbage falls back', () {
    expect(resolveAdhanSound('adhan9'), 'adhan9');
    expect(resolveAdhanSound(null), defaultAdhanSound);
    expect(resolveAdhanSound(''), defaultAdhanSound);
    expect(resolveAdhanSound('adhan99'), defaultAdhanSound);
  });

  test('the native mapping knows exactly the listed recordings', () {
    final player = File(
      'android/app/src/main/kotlin/com/ki1lux/adhani/AdhdanPlayer.kt',
    ).readAsStringSync();
    final mapped =
        RegExp(r'"(adhan\d+)" -> R\.raw\.')
            .allMatches(player)
            .map((m) => m.group(1))
            .toSet();
    expect(mapped, adhanSounds.map((s) => s.id).toSet());
  });

  test('the native default is the Dart default', () {
    final player = File(
      'android/app/src/main/kotlin/com/ki1lux/adhani/AdhdanPlayer.kt',
    ).readAsStringSync();
    final native = RegExp(r'const val DEFAULT_SOUND = "(\w+)"')
        .firstMatch(player)
        ?.group(1);
    expect(native, defaultAdhanSound);
    expect(player, contains('else -> R.raw.$defaultAdhanSound'));
    expect(player, contains('soundResId: Int = R.raw.$defaultAdhanSound'));
  });

  test('no native code hard-codes a sound id as a default', () {
    final kotlin = Directory('android/app/src/main/kotlin')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.kt'));
    for (final file in kotlin) {
      final hardCoded = RegExp(r'\?: "adhan\d+"|, "adhan\d+"\)')
          .hasMatch(file.readAsStringSync());
      expect(hardCoded, isFalse, reason: '${file.path}: use DEFAULT_SOUND');
    }
  });
}

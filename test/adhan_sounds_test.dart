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

  test('the recordings removed for v1 are gone and resolve to the default', () {
    for (final removed in ['adhan4', 'adhan5']) {
      expect(shipped, isNot(contains(removed)));
      expect(resolveAdhanSound(removed), defaultAdhanSound);
    }
  });

  test('a shipped choice is kept; nothing or garbage falls back', () {
    expect(resolveAdhanSound('adhan7'), 'adhan7');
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
}

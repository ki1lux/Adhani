import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:myadhan/model/dhikr.dart';
import 'package:myadhan/services/adhkar_repository.dart';

/// The bundled adhkar (`assets/adhkar/adhkar.json`).
void main() {
  final sections = AdhkarRepository.parse(
    File(AdhkarRepository.assetPath).readAsStringSync(),
  );

  test('every category the tab lists is in the file, with adhkar', () {
    for (final category in AdhkarCategory.values) {
      expect(sections[category]?.items, isNotEmpty, reason: category.id);
    }
  });

  test('every dhikr has text, a positive count and a source', () {
    for (final section in sections.values) {
      for (final d in section.items) {
        expect(d.text.trim(), isNotEmpty);
        expect(d.count, greaterThan(0), reason: d.text);
        expect(d.source.trim(), isNotEmpty, reason: d.text);
        for (final id in [...d.countAfter.keys, ...d.onlyAfter]) {
          expect(id, inInclusiveRange(1, 5), reason: d.text);
        }
      }
    }
  });

  // Cairo has no glyphs for the Quranic pause and annotation marks
  // (U+06D6–U+06ED, U+06DD among them): they would draw as empty boxes in
  // the middle of a verse. Verse ends use ﴿ ﴾ instead, which Cairo has.
  test('no character Cairo cannot draw', () {
    final missing = RegExp('[ۖ-ۭ]');
    for (final section in sections.values) {
      for (final d in section.items) {
        expect(missing.hasMatch(d.text), isFalse, reason: d.text);
      }
    }
  });

  test('after-prayer adhkar vary by prayer as the Sunnah has them', () {
    final after = sections[AdhkarCategory.afterPrayer]!;
    // The tahlil ×10 belongs after Fajr and Maghrib only, and «اللهم إني
    // أسألك علمًا نافعًا» after Fajr only.
    expect(after.itemsFor(1).length, after.items.length);
    expect(after.itemsFor(4).length, after.items.length - 1);
    expect(after.itemsFor(2).length, after.items.length - 2);
    // The Quls, read together as one: thrice after Fajr and Maghrib, once
    // otherwise (Hisn al-Muslim, English edition, item 70).
    final ikhlas = after.items.firstWhere((d) => d.text.contains('الصَّمَدُ'));
    expect(ikhlas.countFor(1), 3);
    expect(ikhlas.countFor(4), 3);
    expect(ikhlas.countFor(3), 1);
    expect(ikhlas.text, contains('النَّاسِ'));
  });
}

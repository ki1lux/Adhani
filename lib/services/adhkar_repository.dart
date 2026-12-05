import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:myadhan/model/dhikr.dart';

/// The adhkar texts, bundled with the app — like everything else here, they
/// work with no connection at all.
///
/// The file is `assets/adhkar/adhkar.json` (Hisn al-Muslim). Quranic text in
/// it carries no pause marks (ۚ ۖ ۗ): Cairo, the app's one typeface, has no
/// glyphs for them, and `test/adhkar_data_test.dart` keeps them out.
class AdhkarRepository {
  const AdhkarRepository();

  static const assetPath = 'assets/adhkar/adhkar.json';

  static Map<AdhkarCategory, AdhkarSection>? _cache;

  Future<Map<AdhkarCategory, AdhkarSection>> load({AssetBundle? bundle}) async {
    final cached = _cache;
    if (cached != null) return cached;
    final raw = await (bundle ?? rootBundle).loadString(assetPath);
    return _cache = parse(raw);
  }

  static Map<AdhkarCategory, AdhkarSection> parse(String raw) {
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final sections = <AdhkarCategory, AdhkarSection>{};
    for (final c in json['categories'] as List<dynamic>) {
      final map = c as Map<String, dynamic>;
      final category = AdhkarCategory.fromId(map['id'] as String);
      if (category == null) continue;
      sections[category] = AdhkarSection(
        category: category,
        title: map['title'] as String,
        items: [
          for (final item in map['items'] as List<dynamic>)
            Dhikr.fromJson(item as Map<String, dynamic>),
        ],
      );
    }
    return sections;
  }
}

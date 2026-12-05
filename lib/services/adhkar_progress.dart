import 'dart:convert';

import 'package:intl/intl.dart' as intl;
import 'package:myadhan/model/dhikr.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Today's reading: how far each session got, and the tasbih total.
///
/// A "session" is one category read once — `morning`, `evening`, `sleep`,
/// `waking` — or the after-prayer adhkar of one prayer, `after_prayer_3`.
/// Each holds one count per dhikr, in the order the category lists them.
class AdhkarDay {
  /// The day these counts belong to — see [AdhkarProgress.dayKey].
  final String day;
  final Map<String, List<int>> sessions;

  /// Tasbih counted today, across every phrase.
  final int tasbih;

  const AdhkarDay({
    required this.day,
    this.sessions = const {},
    this.tasbih = 0,
  });

  static String sessionKey(AdhkarCategory category, [int? prayerId]) =>
      category == AdhkarCategory.afterPrayer && prayerId != null
          ? '${category.id}_$prayerId'
          : category.id;

  /// The count reached for dhikr [index] of session [key].
  int countAt(String key, int index) {
    final counts = sessions[key];
    if (counts == null || index >= counts.length) return 0;
    return counts[index];
  }

  /// How many of [targets] (one per dhikr) have been reached in [key].
  int completedIn(String key, List<int> targets) {
    var done = 0;
    for (var i = 0; i < targets.length; i++) {
      if (countAt(key, i) >= targets[i]) done++;
    }
    return done;
  }

  bool isComplete(String key, List<int> targets) =>
      targets.isNotEmpty && completedIn(key, targets) == targets.length;

  AdhkarDay copyWith({Map<String, List<int>>? sessions, int? tasbih}) =>
      AdhkarDay(
        day: day,
        sessions: sessions ?? this.sessions,
        tasbih: tasbih ?? this.tasbih,
      );

  Map<String, dynamic> toJson() => {
    'day': day,
    'sessions': sessions,
    'tasbih': tasbih,
  };

  factory AdhkarDay.fromJson(Map<String, dynamic> json) => AdhkarDay(
    day: json['day'] as String? ?? '',
    sessions: {
      for (final e
          in ((json['sessions'] as Map<String, dynamic>?) ?? const {}).entries)
        e.key: [for (final c in e.value as List<dynamic>) c as int],
    },
    tasbih: json['tasbih'] as int? ?? 0,
  );
}

/// Reads and writes [AdhkarDay] under one SharedPreferences key.
///
/// Dart-only: the native side never reads reading progress, so this key is
/// not part of the shared-storage contract in CLAUDE.md.
class AdhkarProgress {
  const AdhkarProgress._();

  static const key = 'adhkar_progress';

  /// The day a reading counts towards.
  ///
  /// Rolls over at 03:00 rather than midnight, so the sleep adhkar read at
  /// 23:30 still count as done at 00:30 instead of being asked for again.
  static String dayKey(DateTime now) => intl.DateFormat(
    'yyyy-MM-dd',
  ).format(now.subtract(const Duration(hours: 3)));

  /// Today's progress — empty when what is stored belongs to an earlier day.
  static AdhkarDay read(SharedPreferences prefs, DateTime now) {
    final today = dayKey(now);
    final raw = prefs.getString(key);
    if (raw != null) {
      try {
        final stored = AdhkarDay.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        if (stored.day == today) return stored;
      } catch (_) {
        // A corrupt value is only yesterday's reading; start the day fresh.
      }
    }
    return AdhkarDay(day: today);
  }

  static Future<void> write(SharedPreferences prefs, AdhkarDay day) =>
      prefs.setString(key, jsonEncode(day.toJson()));
}

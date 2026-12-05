import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:myadhan/model/dhikr.dart';
import 'package:myadhan/services/adhkar_progress.dart';
import 'package:myadhan/services/adhkar_repository.dart';
import 'package:myadhan/services/app_logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The bundled adhkar, by category.
final adhkarSectionsProvider =
    FutureProvider<Map<AdhkarCategory, AdhkarSection>>(
      (ref) => const AdhkarRepository().load(),
    );

/// Today's reading progress, persisted as it changes.
final adhkarProgressProvider =
    StateNotifierProvider<AdhkarProgressNotifier, AdhkarDay>(
      (ref) => AdhkarProgressNotifier(),
    );

class AdhkarProgressNotifier extends StateNotifier<AdhkarDay> {
  final DateTime Function() _clock;
  late final Future<SharedPreferences> _prefs;

  AdhkarProgressNotifier({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      super(AdhkarDay(day: AdhkarProgress.dayKey((clock ?? DateTime.now)()))) {
    _prefs = SharedPreferences.getInstance();
    unawaited(_prefs.then((p) => state = AdhkarProgress.read(p, _clock())));
  }

  /// The stored state, rolled to a fresh day when the day has changed since.
  Future<(SharedPreferences, AdhkarDay)> _current() async {
    final prefs = await _prefs;
    if (state.day != AdhkarProgress.dayKey(_clock())) {
      state = AdhkarProgress.read(prefs, _clock());
    }
    return (prefs, state);
  }

  /// Called when a screen comes back into view after the app sat in the
  /// background overnight.
  Future<void> rollDayIfNeeded() async => _current();

  Future<void> setCount(String session, int index, int value) async {
    final (prefs, day) = await _current();
    final counts = [...?day.sessions[session]];
    while (counts.length <= index) {
      counts.add(0);
    }
    counts[index] = value;
    state = day.copyWith(sessions: {...day.sessions, session: counts});
    await AdhkarProgress.write(prefs, state);
  }

  Future<void> resetSession(String session) async {
    final (prefs, day) = await _current();
    state = day.copyWith(sessions: {...day.sessions}..remove(session));
    await AdhkarProgress.write(prefs, state);
  }

  Future<void> addTasbih(int count) async {
    if (count <= 0) return;
    final (prefs, day) = await _current();
    state = day.copyWith(tasbih: day.tasbih + count);
    await AdhkarProgress.write(prefs, state);
  }
}

/// The Adhkar section of Settings.
class AdhkarSettings {
  /// Read by `AdhkarReminder.kt` as `flutter.adhkar_reminder_morning` /
  /// `flutter.adhkar_reminder_evening` — rename on both sides or not at all
  /// (CLAUDE.md, the shared-storage contract).
  static const morningReminderKey = 'adhkar_reminder_morning';
  static const eveningReminderKey = 'adhkar_reminder_evening';
  static const homeCardKey = 'adhkar_home_card';
  static const vibrationKey = 'tasbih_vibration';
  static const fontSizeKey = 'adhkar_font_size';

  /// Reminders are off until the user asks for them: a notification the
  /// user never chose is the fastest way to have all of them switched off.
  final bool morningReminder;
  final bool eveningReminder;

  /// The due-adhkar card under Home's next-prayer card.
  final bool homeCard;
  final bool tasbihVibration;

  /// 0 small, 1 medium, 2 large — see [AdhkarSettings.fontSizes].
  final int fontSize;

  const AdhkarSettings({
    this.morningReminder = false,
    this.eveningReminder = false,
    this.homeCard = true,
    this.tasbihVibration = true,
    this.fontSize = 1,
  });

  static const fontSizeLabels = ['صغير', 'متوسط', 'كبير'];

  /// The reader's text size for a dhikr of [length] characters: long ones
  /// step down so a whole dhikr fits a screen more often than not.
  double textSizeFor(int length) {
    final base = switch (length) {
      > 320 => 19.0,
      > 120 => 21.0,
      > 40 => 24.0,
      _ => 30.0,
    };
    return base + (fontSize - 1) * 3;
  }

  AdhkarSettings copyWith({
    bool? morningReminder,
    bool? eveningReminder,
    bool? homeCard,
    bool? tasbihVibration,
    int? fontSize,
  }) => AdhkarSettings(
    morningReminder: morningReminder ?? this.morningReminder,
    eveningReminder: eveningReminder ?? this.eveningReminder,
    homeCard: homeCard ?? this.homeCard,
    tasbihVibration: tasbihVibration ?? this.tasbihVibration,
    fontSize: fontSize ?? this.fontSize,
  );
}

final adhkarSettingsProvider =
    StateNotifierProvider<AdhkarSettingsNotifier, AdhkarSettings>(
      (ref) => AdhkarSettingsNotifier(),
    );

class AdhkarSettingsNotifier extends StateNotifier<AdhkarSettings> {
  static const _channel = MethodChannel('com.myadhan/notification');

  late final Future<SharedPreferences> _prefs;

  AdhkarSettingsNotifier() : super(const AdhkarSettings()) {
    _prefs = SharedPreferences.getInstance();
    unawaited(_load());
  }

  Future<void> _load() async {
    final p = await _prefs;
    const d = AdhkarSettings();
    state = AdhkarSettings(
      morningReminder:
          p.getBool(AdhkarSettings.morningReminderKey) ?? d.morningReminder,
      eveningReminder:
          p.getBool(AdhkarSettings.eveningReminderKey) ?? d.eveningReminder,
      homeCard: p.getBool(AdhkarSettings.homeCardKey) ?? d.homeCard,
      tasbihVibration:
          p.getBool(AdhkarSettings.vibrationKey) ?? d.tasbihVibration,
      fontSize: (p.getInt(AdhkarSettings.fontSizeKey) ?? d.fontSize).clamp(
        0,
        2,
      ),
    );
  }

  Future<void> setMorningReminder(bool on) async {
    state = state.copyWith(morningReminder: on);
    await (await _prefs).setBool(AdhkarSettings.morningReminderKey, on);
    await _rearm();
  }

  Future<void> setEveningReminder(bool on) async {
    state = state.copyWith(eveningReminder: on);
    await (await _prefs).setBool(AdhkarSettings.eveningReminderKey, on);
    await _rearm();
  }

  Future<void> setHomeCard(bool on) async {
    state = state.copyWith(homeCard: on);
    await (await _prefs).setBool(AdhkarSettings.homeCardKey, on);
  }

  Future<void> setTasbihVibration(bool on) async {
    state = state.copyWith(tasbihVibration: on);
    await (await _prefs).setBool(AdhkarSettings.vibrationKey, on);
  }

  Future<void> setFontSize(int size) async {
    state = state.copyWith(fontSize: size.clamp(0, 2));
    await (await _prefs).setInt(AdhkarSettings.fontSizeKey, state.fontSize);
  }

  /// The native scheduler arms (or cancels) the reminders from the prefs just
  /// written — the same call every writer of prayer data ends with.
  Future<void> _rearm() async {
    try {
      await _channel.invokeMethod('rescheduleFromPrefs');
    } catch (e) {
      logWarning('Could not re-arm the adhkar reminders', e);
    }
  }
}

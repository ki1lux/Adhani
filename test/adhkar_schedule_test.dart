import 'package:flutter_test/flutter_test.dart';
import 'package:myadhan/model/PrayerTimeModel.dart';
import 'package:myadhan/model/dhikr.dart';
import 'package:myadhan/services/adhkar_progress.dart';
import 'package:myadhan/services/adhkar_schedule.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Which adhkar the Adhkar tab and Home put first (`suggestAdhkar`).
void main() {
  // Batna, 2 December 2026, as the mosque had it.
  DateTime at(int h, int m) => DateTime(2026, 12, 2, h, m);
  final times = PrayerTimeModel(
    fajer: at(5, 58),
    dhuhr: at(12, 26),
    asr: at(15, 6),
    maghrib: at(17, 26),
    isha: at(18, 49),
    dateOnHijri: '',
  );

  AdhkarSuggestion? suggest(DateTime now, {Set<String> done = const {}}) =>
      suggestAdhkar(
        times: times,
        now: now,
        isDone: (c, p) => done.contains(AdhkarDay.sessionKey(c, p)),
      );

  test('after a prayer, its adhkar come first', () {
    final s = suggest(at(15, 20))!;
    expect(s.category, AdhkarCategory.afterPrayer);
    expect(s.prayerId, 3);
    expect(s.timing, AdhkarTiming.now);
  });

  test('then the evening adhkar, until Isha', () {
    final s = suggest(at(15, 20), done: {'after_prayer_3'})!;
    expect(s.category, AdhkarCategory.evening);
    expect(s.at, times.isha);
    expect(suggest(at(16, 0))!.category, AdhkarCategory.evening);
  });

  test('morning adhkar from Fajr to Dhuhr', () {
    expect(suggest(at(7, 0))!.category, AdhkarCategory.morning);
    expect(suggest(at(7, 0))!.at, times.dhuhr);
  });

  test('between Dhuhr and Asr: nothing due, the evening adhkar are next', () {
    final s = suggest(at(13, 30))!;
    expect(s.timing, AdhkarTiming.next);
    expect(s.category, AdhkarCategory.evening);
    expect(s.at, times.asr);
  });

  test('before Fajr is the night: the sleep adhkar', () {
    final s = suggest(at(1, 0))!;
    expect(s.category, AdhkarCategory.sleep);
    // Read already: the morning adhkar are next.
    final next = suggest(at(1, 0), done: {'sleep'})!;
    expect(next.timing, AdhkarTiming.next);
    expect(next.category, AdhkarCategory.morning);
  });

  test('all done and nothing left today: no suggestion', () {
    expect(suggest(at(20, 0), done: {'after_prayer_5', 'evening'}), isNull);
  });

  test('the prayer an after-prayer reading belongs to', () {
    expect(latestPrayerId(times, at(15, 20)), 3);
    expect(latestPrayerId(times, at(4, 0)), 5);
  });

  test('progress is per day, and the day turns at 03:00', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final night = DateTime(2026, 12, 2, 23, 30);
    final day = AdhkarProgress.read(prefs, night);
    await AdhkarProgress.write(
      prefs,
      day.copyWith(
        sessions: {
          'sleep': [1, 3],
        },
      ),
    );

    // Half past midnight is still the same adhkar day…
    final after = AdhkarProgress.read(prefs, DateTime(2026, 12, 3, 0, 30));
    expect(after.isComplete('sleep', [1, 3]), isTrue);
    // …the next morning is a new one.
    final morning = AdhkarProgress.read(prefs, DateTime(2026, 12, 3, 6, 0));
    expect(morning.sessions, isEmpty);
  });
}

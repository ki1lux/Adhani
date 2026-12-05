import 'package:intl/intl.dart' as intl;
import 'package:myadhan/model/PrayerTimeModel.dart';
import 'package:myadhan/model/dhikr.dart';

/// Whether a suggestion is due now or is the next one coming.
enum AdhkarTiming { now, next }

/// The adhkar the Adhkar tab (and Home) put first.
class AdhkarSuggestion {
  final AdhkarCategory category;

  /// For [AdhkarCategory.afterPrayer]: which prayer they follow.
  final int? prayerId;
  final AdhkarTiming timing;

  /// When the window closes ([AdhkarTiming.now]) or opens
  /// ([AdhkarTiming.next]).
  final DateTime at;

  const AdhkarSuggestion({
    required this.category,
    required this.timing,
    required this.at,
    this.prayerId,
  });

  /// "أذكار بعد صلاة العصر" for after-prayer, else the category's own title.
  String title(String categoryTitle) =>
      category == AdhkarCategory.afterPrayer && prayerId != null
          ? 'أذكار بعد صلاة ${prayerNamesById[prayerId]}'
          : categoryTitle;

  /// The line under the title: when the window ends, or when it starts.
  String get caption {
    final time = intl.DateFormat('HH:mm', 'en').format(at);
    if (timing == AdhkarTiming.next) {
      return switch (category) {
        AdhkarCategory.morning => 'يبدأ وقتها مع الفجر $time',
        AdhkarCategory.evening => 'يبدأ وقتها مع العصر $time',
        _ => 'يبدأ وقتها $time',
      };
    }
    return switch (category) {
      AdhkarCategory.morning => 'وقتها الآن، حتى الظهر $time',
      AdhkarCategory.evening => 'وقتها الآن، حتى العشاء $time',
      AdhkarCategory.sleep => 'قبل أن تنام',
      _ => 'بعد الصلاة',
    };
  }
}

/// How long after the Adhan the after-prayer adhkar stay suggested: time for
/// the Iqamah (up to 30 minutes in this app) and the prayer itself.
const afterPrayerWindow = Duration(minutes: 45);

/// Which adhkar are due at [now], or failing that the next ones.
///
/// Windows, on the day [times] describes:
///  * after each prayer — its Adhan to [afterPrayerWindow] later;
///  * morning — Fajr until Dhuhr (best before sunrise, but read until the
///    forenoon by many, and the app shouldn't call a late reading "missed");
///  * evening — Asr until Isha;
///  * sleep — any time before Fajr. [times] switches to tomorrow's at
///    Isha + 35 min (see `prayerTimesProvider`), so "before Fajr" is exactly
///    the night.
///
/// After-prayer comes first: it is the most time-bound. Anything already
/// [isDone] today is skipped. Returns null when nothing is due and nothing
/// else is coming before the schedule rolls over.
AdhkarSuggestion? suggestAdhkar({
  required PrayerTimeModel times,
  required DateTime now,
  required bool Function(AdhkarCategory category, int? prayerId) isDone,
}) {
  final prayers = <int, DateTime>{
    1: times.fajer,
    2: times.dhuhr,
    3: times.asr,
    4: times.maghrib,
    5: times.isha,
  };

  bool within(DateTime start, DateTime end) =>
      !now.isBefore(start) && now.isBefore(end);

  for (final id in [5, 4, 3, 2, 1]) {
    final adhan = prayers[id]!;
    final end = adhan.add(afterPrayerWindow);
    if (within(adhan, end) && !isDone(AdhkarCategory.afterPrayer, id)) {
      return AdhkarSuggestion(
        category: AdhkarCategory.afterPrayer,
        prayerId: id,
        timing: AdhkarTiming.now,
        at: end,
      );
    }
  }

  if (within(times.fajer, times.dhuhr) &&
      !isDone(AdhkarCategory.morning, null)) {
    return AdhkarSuggestion(
      category: AdhkarCategory.morning,
      timing: AdhkarTiming.now,
      at: times.dhuhr,
    );
  }
  if (within(times.asr, times.isha) && !isDone(AdhkarCategory.evening, null)) {
    return AdhkarSuggestion(
      category: AdhkarCategory.evening,
      timing: AdhkarTiming.now,
      at: times.isha,
    );
  }
  if (now.isBefore(times.fajer) && !isDone(AdhkarCategory.sleep, null)) {
    return AdhkarSuggestion(
      category: AdhkarCategory.sleep,
      timing: AdhkarTiming.now,
      at: times.fajer,
    );
  }

  final upcoming = [
    (AdhkarCategory.morning, times.fajer),
    (AdhkarCategory.evening, times.asr),
  ].where((c) => c.$2.isAfter(now) && !isDone(c.$1, null));
  if (upcoming.isEmpty) return null;
  final next = upcoming.reduce((a, b) => a.$2.isBefore(b.$2) ? a : b);
  return AdhkarSuggestion(
    category: next.$1,
    timing: AdhkarTiming.next,
    at: next.$2,
  );
}

/// The prayer whose after-prayer adhkar a reader opened from the list means:
/// the last one whose Adhan has passed, or Isha before the day's first.
int latestPrayerId(PrayerTimeModel times, DateTime now) {
  final prayers = [
    times.fajer,
    times.dhuhr,
    times.asr,
    times.maghrib,
    times.isha,
  ];
  for (var i = prayers.length - 1; i >= 0; i--) {
    if (!prayers[i].isAfter(now)) return i + 1;
  }
  return 5;
}

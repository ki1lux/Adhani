/// One dhikr as it ships in `assets/adhkar/adhkar.json`.
class Dhikr {
  final String text;

  /// How many times to say it.
  final int count;

  /// After-prayer adhkar whose count depends on the prayer: the three Quls
  /// are said once after every prayer but three times after Fajr and Maghrib.
  /// Keyed by prayer id (1..5 = Fajr..Isha).
  final Map<int, int> countAfter;

  /// When set, the dhikr belongs only after these prayers (e.g. the ten
  /// tahlils said only after Fajr and Maghrib). Empty means every prayer.
  final List<int> onlyAfter;

  /// Its virtue, in a sentence — optional.
  final String? virtue;

  /// Where it is narrated, or the sura and verse.
  final String source;

  const Dhikr({
    required this.text,
    required this.count,
    required this.source,
    this.virtue,
    this.countAfter = const {},
    this.onlyAfter = const [],
  });

  factory Dhikr.fromJson(Map<String, dynamic> json) => Dhikr(
    text: json['text'] as String,
    count: json['count'] as int,
    source: json['source'] as String,
    virtue: json['virtue'] as String?,
    countAfter: {
      for (final e
          in ((json['count_after'] as Map<String, dynamic>?) ?? const {})
              .entries)
        int.parse(e.key): e.value as int,
    },
    onlyAfter: [
      for (final id in (json['only_after'] as List<dynamic>?) ?? const [])
        id as int,
    ],
  );

  /// The count to reach after prayer [prayerId], or in general when null.
  int countFor(int? prayerId) =>
      prayerId == null ? count : (countAfter[prayerId] ?? count);

  bool appliesAfter(int? prayerId) =>
      prayerId == null || onlyAfter.isEmpty || onlyAfter.contains(prayerId);
}

/// The five groups of the Adhkar tab, in the order it lists them.
enum AdhkarCategory {
  morning('morning'),
  evening('evening'),
  afterPrayer('after_prayer'),
  sleep('sleep'),
  waking('waking');

  /// The id used in the JSON, in the stored progress, and by the native
  /// reminder (`AdhkarReminder.kt`) when it asks the app to open a category.
  final String id;

  const AdhkarCategory(this.id);

  static AdhkarCategory? fromId(String? id) {
    for (final c in values) {
      if (c.id == id) return c;
    }
    return null;
  }
}

/// A category's title and adhkar.
class AdhkarSection {
  final AdhkarCategory category;
  final String title;
  final List<Dhikr> items;

  const AdhkarSection({
    required this.category,
    required this.title,
    required this.items,
  });

  /// The adhkar to read after prayer [prayerId] (all of them when null).
  List<Dhikr> itemsFor(int? prayerId) =>
      items.where((d) => d.appliesAfter(prayerId)).toList(growable: false);
}

/// Prayer names as the rest of the app writes them, by id.
const prayerNamesById = <int, String>{
  1: 'الفجر',
  2: 'الظهر',
  3: 'العصر',
  4: 'المغرب',
  5: 'العشاء',
};

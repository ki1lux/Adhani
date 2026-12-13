import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:myadhan/model/dhikr.dart';
import 'package:myadhan/providers/adhkar_provider.dart';
import 'package:myadhan/providers/prayer_times_provider.dart';
import 'package:myadhan/services/adhkar_progress.dart';
import 'package:myadhan/services/adhkar_schedule.dart';
import 'package:myadhan/theme/app_colors.dart';
import 'package:myadhan/view/AccentCard.dart';
import 'package:myadhan/view/AdhkarReaderScreen.dart';

/// Pieces the Adhkar tab, the reader and Home share.

/// The flat silhouette for each category (DESIGN_IDENTITY.md §2: one fill,
/// no strokes). The beads are the tab's own icon, and the tasbih's.
String adhkarIconAsset(AdhkarCategory category) => switch (category) {
  AdhkarCategory.morning => 'assets/adhkar/sun.svg',
  AdhkarCategory.evening => 'assets/adhkar/moon.svg',
  AdhkarCategory.afterPrayer => 'assets/adhkar/mosque.svg',
  AdhkarCategory.sleep => 'assets/adhkar/sleep.svg',
  AdhkarCategory.waking => 'assets/adhkar/sunrise.svg',
};

const tasbihIconAsset = 'assets/adhkar/beads.svg';

class AdhkarGlyph extends StatelessWidget {
  final String asset;
  final Color color;
  final double size;

  const AdhkarGlyph(
    this.asset, {
    super.key,
    this.color = AppColors.secondary,
    this.size = 20,
  });

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    asset,
    width: size,
    height: size,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}

/// The count to reach for each dhikr of [section] after prayer [prayerId].
List<int> adhkarTargets(AdhkarSection section, int? prayerId) => [
  for (final d in section.itemsFor(prayerId)) d.countFor(prayerId),
];

/// Opens the reader on [category] (after prayer [prayerId], for
/// after-prayer adhkar).
Future<void> openAdhkarReader(
  BuildContext context,
  AdhkarCategory category, {
  int? prayerId,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => AdhkarReaderScreen(category: category, prayerId: prayerId),
  ),
);

/// Rebuilds once a minute, on the minute — what a suggestion needs to move
/// from one window to the next while its screen stays open.
class MinuteTicker extends StatefulWidget {
  final WidgetBuilder builder;

  const MinuteTicker({super.key, required this.builder});

  @override
  State<MinuteTicker> createState() => _MinuteTickerState();
}

class _MinuteTickerState extends State<MinuteTicker> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  void _schedule() {
    final now = DateTime.now();
    final next = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute + 1,
    );
    _timer = Timer(next.difference(now), () {
      if (!mounted) return;
      setState(() {});
      _schedule();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

/// Everything a suggestion needs, read together — null until the prayer
/// times and the adhkar have both loaded.
class AdhkarNow {
  final AdhkarSuggestion suggestion;
  final AdhkarSection section;
  final List<int> targets;
  final int done;

  const AdhkarNow(this.suggestion, this.section, this.targets, this.done);

  String get title => suggestion.title(section.title);

  static AdhkarNow? read(WidgetRef ref, {DateTime? now}) {
    final times = ref.watch(prayerTimesProvider).valueOrNull;
    final sections = ref.watch(adhkarSectionsProvider).valueOrNull;
    final progress = ref.watch(adhkarProgressProvider);
    if (times == null || sections == null) return null;

    final suggestion = suggestAdhkar(
      times: times,
      now: now ?? DateTime.now(),
      isDone: (category, prayerId) {
        final section = sections[category];
        if (section == null) return true;
        return progress.isComplete(
          AdhkarDay.sessionKey(category, prayerId),
          adhkarTargets(section, prayerId),
        );
      },
    );
    if (suggestion == null) return null;
    final section = sections[suggestion.category];
    if (section == null) return null;
    final targets = adhkarTargets(section, suggestion.prayerId);
    final done = progress.completedIn(
      AdhkarDay.sessionKey(suggestion.category, suggestion.prayerId),
      targets,
    );
    return AdhkarNow(suggestion, section, targets, done);
  }

  void open(BuildContext context) => openAdhkarReader(
    context,
    suggestion.category,
    prayerId: suggestion.prayerId,
  );
}

/// The Adhkar tab's lead card: what is due now, in the accent card the
/// next prayer uses on Home — accent means "now / next".
class AdhkarSuggestionCard extends StatelessWidget {
  final AdhkarNow now;

  const AdhkarSuggestionCard({super.key, required this.now});

  @override
  Widget build(BuildContext context) {
    final due = now.suggestion.timing == AdhkarTiming.now;
    final total = now.targets.length;
    final started = now.done > 0;
    final action = !due ? 'اقرأ الآن' : (started ? 'متابعة' : 'ابدأ');

    return Semantics(
      container: true,
      child: AccentCard(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => now.open(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 22, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: due ? AppColors.accent : AppColors.faint,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        due ? 'وقتها الآن' : 'التالي',
                        style: const TextStyle(
                          fontFamily: 'cairo',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          now.suggestion.caption,
                          textAlign: TextAlign.end,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'cairo',
                            fontSize: 12.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                now.title,
                                maxLines: 1,
                                style: const TextStyle(
                                  fontFamily: 'cairo',
                                  fontSize: 26,
                                  height: 1.35,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.accent,
                                ),
                              ),
                            ),
                            Text(
                              started
                                  ? 'قرأت ${now.done} من $total'
                                  : '$total ${total > 10 ? 'ذكرًا' : 'أذكار'}',
                              style: const TextStyle(
                                fontFamily: 'cairo',
                                fontSize: 13.5,
                                color: AppColors.secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      _CardButton(
                        label: action,
                        onPressed: () => now.open(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  AdhkarProgressBar(
                    value: total == 0 ? 0 : now.done / total,
                    semanticsLabel: 'قرأت ${now.done} من $total',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CardButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;

  const _CardButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.accentFill,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
        side: BorderSide(color: AppColors.accentBorder),
      ),
      child: InkWell(
        onTap: onPressed,
        customBorder: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
        // Capped, with the label shrinking to fit: at the 1.3x text-scale
        // ceiling on a 320dp phone the longest label ("اقرأ الآن") pushed
        // the card's title column off the row.
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: 44,
            minWidth: 88,
            maxWidth: 150,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontFamily: 'cairo',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.body,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: AppColors.body,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A thin rounded progress track, filled in the accent gradient.
class AdhkarProgressBar extends StatelessWidget {
  final double value;
  final String semanticsLabel;
  final double height;

  const AdhkarProgressBar({
    super.key,
    required this.value,
    required this.semanticsLabel,
    this.height = 6,
  });

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0);
    return Semantics(
      label: semanticsLabel,
      child: ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(height / 2),
          child: SizedBox(
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: AppColors.barFill),
                FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: v,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: AlignmentDirectional.centerStart,
                        end: AlignmentDirectional.centerEnd,
                        colors: [AppColors.accent, AppColors.accentDeep],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Home's one line about adhkar: shown only while some are due, under the
/// next-prayer card — a quiet row, not a second accent card competing with
/// the one above it. Settings → الأذكار can turn it off.
class AdhkarHomeCard extends ConsumerWidget {
  const AdhkarHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(adhkarSettingsProvider).homeCard) {
      return const SizedBox.shrink();
    }
    return MinuteTicker(
      builder:
          (context) => Consumer(
            builder: (context, ref, _) {
              final now = AdhkarNow.read(ref);
              if (now == null || now.suggestion.timing != AdhkarTiming.now) {
                return const SizedBox.shrink();
              }
              final total = now.targets.length;
              return Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Material(
                  color: AppColors.cardFill,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(24)),
                    side: BorderSide(color: AppColors.hairline),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => now.open(context),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 16, 10),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.accentFillSoft,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.accentBorderSoft,
                              ),
                            ),
                            child: AdhkarGlyph(
                              adhkarIconAsset(now.suggestion.category),
                              color: AppColors.accent,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  now.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'cairo',
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.body,
                                  ),
                                ),
                                Text(
                                  now.done > 0
                                      ? 'قرأت ${now.done} من $total'
                                      : now.suggestion.caption,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'cairo',
                                    fontSize: 12,
                                    color: AppColors.label,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: AppColors.faint,
                            size: 22,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
    );
  }
}

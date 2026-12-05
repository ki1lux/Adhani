import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:myadhan/model/dhikr.dart';
import 'package:myadhan/providers/adhkar_provider.dart';
import 'package:myadhan/providers/prayer_times_provider.dart';
import 'package:myadhan/services/adhkar_progress.dart';
import 'package:myadhan/services/adhkar_schedule.dart';
import 'package:myadhan/theme/app_colors.dart';
import 'package:myadhan/view/AdhkarWidgets.dart';
import 'package:myadhan/view/AppBackground.dart';
import 'package:myadhan/view/AppOrnaments.dart';
import 'package:myadhan/view/TasbihScreen.dart';

/// The Adhkar tab: what is due now, then every category and the tasbih.
class AdhkarScreen extends StatelessWidget {
  const AdhkarScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.surface,
        body: AppBackground(
          child: SafeArea(
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: MinuteTicker(
                  builder:
                      (context) => Consumer(
                        builder: (context, ref, _) {
                          final now = AdhkarNow.read(ref);
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const HairlineHeading.title(
                                'الأذكـــار',
                                semanticsLabel: 'الأذكار',
                              ),
                              const SizedBox(height: 24),
                              if (now != null) ...[
                                AdhkarSuggestionCard(now: now),
                                const SizedBox(height: 28),
                              ],
                              const HairlineHeading('كل الأذكار'),
                              const SizedBox(height: 12),
                              const _Categories(),
                              // Clears the floating bottom nav bar (MainScreen's
                              // Scaffold uses extendBody: true).
                              const SizedBox(height: 100),
                            ],
                          );
                        },
                      ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Categories extends ConsumerWidget {
  const _Categories();

  static const _captions = {
    AdhkarCategory.morning: 'من الفجر إلى الظهر',
    AdhkarCategory.evening: 'من العصر إلى العشاء',
    AdhkarCategory.afterPrayer: 'بعد كل صلاة',
    AdhkarCategory.sleep: 'قبل أن تنام',
    AdhkarCategory.waking: 'حين تستيقظ',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sections = ref.watch(adhkarSectionsProvider).valueOrNull ?? const {};
    final progress = ref.watch(adhkarProgressProvider);
    final times = ref.watch(prayerTimesProvider).valueOrNull;

    final rows = <Widget>[];
    for (final category in AdhkarCategory.values) {
      final section = sections[category];
      if (section == null) continue;

      if (category == AdhkarCategory.afterPrayer) {
        final prayed = [
          for (var id = 1; id <= 5; id++)
            progress.isComplete(
              AdhkarDay.sessionKey(category, id),
              adhkarTargets(section, id),
            ),
        ];
        final count = prayed.where((p) => p).length;
        rows.add(
          _Row(
            asset: adhkarIconAsset(category),
            title: section.title,
            subtitleWidget: _PrayerDots(prayed: prayed),
            trailing: count == 5 ? const _DoneMark() : _Count('$count من 5'),
            onTap:
                () => openAdhkarReader(
                  context,
                  category,
                  prayerId:
                      times == null ? 5 : latestPrayerId(times, DateTime.now()),
                ),
          ),
        );
        continue;
      }

      final targets = adhkarTargets(section, null);
      final key = AdhkarDay.sessionKey(category);
      final done = progress.completedIn(key, targets);
      rows.add(
        _Row(
          asset: adhkarIconAsset(category),
          title: section.title,
          subtitle: _captions[category],
          trailing:
              done == targets.length
                  ? const _DoneMark()
                  : done > 0
                  ? _Count('$done من ${targets.length}')
                  : null,
          onTap: () => openAdhkarReader(context, category),
        ),
      );
    }

    rows.add(
      _Row(
        asset: tasbihIconAsset,
        title: 'المسبحة',
        subtitle: 'عدّاد حرّ للتسبيح',
        trailing:
            progress.tasbih > 0 ? _Count('اليوم ${progress.tasbih}') : null,
        onTap:
            () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const TasbihScreen()),
            ),
      ),
    );

    return AppPanel(children: rows);
  }
}

class _Row extends StatelessWidget {
  final String asset;
  final String title;
  final String? subtitle;
  final Widget? subtitleWidget;
  final Widget? trailing;
  final VoidCallback onTap;

  const _Row({
    required this.asset,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.subtitleWidget,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              IconBadge(size: 40, child: AdhkarGlyph(asset)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'cairo',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.body,
                      ),
                    ),
                    if (subtitleWidget != null)
                      subtitleWidget!
                    else if (subtitle != null)
                      Text(
                        subtitle!,
                        style: const TextStyle(
                          fontFamily: 'cairo',
                          fontSize: 12,
                          height: 1.4,
                          color: AppColors.label,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              trailing ??
                  const Icon(
                    // Mirrors under RTL into a left-pointing "onward" mark.
                    Icons.chevron_right_rounded,
                    color: AppColors.faint,
                    size: 22,
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  final String text;

  const _Count(this.text);

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontFamily: 'cairo',
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      color: AppColors.secondary,
    ),
  );
}

/// Finished today — said in words as well as in the success green, so the
/// colour never carries the meaning alone.
class _DoneMark extends StatelessWidget {
  const _DoneMark();

  @override
  Widget build(BuildContext context) => const Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.check_rounded, size: 16, color: AppColors.success),
      SizedBox(width: 3),
      Text(
        'تمّت اليوم',
        style: TextStyle(
          fontFamily: 'cairo',
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: AppColors.success,
        ),
      ),
    ],
  );
}

/// Today's five prayers, one dot each, filled once that prayer's adhkar are
/// read.
class _PrayerDots extends StatelessWidget {
  final List<bool> prayed;

  const _PrayerDots({required this.prayed});

  @override
  Widget build(BuildContext context) {
    final names = [
      for (var i = 0; i < 5; i++)
        if (prayed[i]) prayerNamesById[i + 1],
    ];
    return Semantics(
      label:
          names.isEmpty
              ? 'لم تُقرأ بعد اليوم'
              : 'قُرئت اليوم بعد: ${names.join('، ')}',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Row(
            children: [
              for (var i = 0; i < 5; i++) ...[
                if (i > 0) const SizedBox(width: 5),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: prayed[i] ? AppColors.accent : null,
                    border:
                        prayed[i]
                            ? null
                            : Border.all(color: AppColors.outline, width: 1.5),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

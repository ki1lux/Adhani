import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' as intl;
import 'package:myadhan/model/PrayerTimeModel.dart';
import 'package:myadhan/providers/prayer_times_provider.dart';
import 'package:myadhan/theme/app_colors.dart';
import 'package:myadhan/view/AccentCard.dart';
import 'package:myadhan/view/AppOrnaments.dart';
import 'package:myadhan/view/CountDown.dart';

/// The Home screen's focal point: which prayer is next, and how long until
/// it. Reuses [CountdownTimer]'s existing Adhan/Iqamah state machine
/// (via its `onPrayerInfo` callback) rather than recomputing "what's next"
/// independently, so the displayed name can never drift out of sync with
/// the ticking countdown.
class NextPrayerCard extends ConsumerStatefulWidget {
  const NextPrayerCard({super.key});

  @override
  ConsumerState<NextPrayerCard> createState() => _NextPrayerCardState();
}

class _NextPrayerCardState extends ConsumerState<NextPrayerCard> {
  static const _accent = AppColors.accent;
  static const _muted = AppColors.secondary;
  static const _content = AppColors.heading;

  static const _prayerTimeKeys = {
    'الفجر': 'fajer',
    'الظهر': 'dhuhr',
    'العصر': 'asr',
    'المغرب': 'maghrib',
    'العشاء': 'isha',
  };

  /// Built once rather than per rebuild. 24-hour, matching the prayer list —
  /// the strip is five times in a row, and five "AM/PM" suffixes would not
  /// fit the columns.
  static final _stripTimeFormat = intl.DateFormat('HH:mm');

  String? _prayerName;
  bool _isAdhanPhase = true;

  void _handlePrayerInfo(String name, bool isAdhanPhase) {
    if (_prayerName == name && _isAdhanPhase == isAdhanPhase) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _prayerName = name;
        _isAdhanPhase = isAdhanPhase;
      });
    });
  }

  DateTime? _timeOf(String prayerName, PrayerTimeModel data) {
    switch (_prayerTimeKeys[prayerName]) {
      case 'fajer':
        return data.fajer;
      case 'dhuhr':
        return data.dhuhr;
      case 'asr':
        return data.asr;
      case 'maghrib':
        return data.maghrib;
      case 'isha':
        return data.isha;
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final prayerTimesAsync = ref.watch(prayerTimesProvider);

    final showError = prayerTimesAsync.hasError && _prayerName == null;
    final showLoading = prayerTimesAsync.isLoading && _prayerName == null;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: AccentCard(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            switchInCurve: Curves.easeInOut,
            switchOutCurve: Curves.easeInOut,
            child:
                showError
                    ? _buildError(key: const ValueKey('error'))
                    : showLoading
                    ? _buildLoading(key: const ValueKey('loading'))
                    : _buildReady(
                      key: ValueKey('$_prayerName-$_isAdhanPhase'),
                      data: prayerTimesAsync.value,
                    ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoading({required Key key}) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: const [
        Text(
          'الصلاة القادمة',
          style: TextStyle(fontFamily: 'cairo', fontSize: 14, color: _muted),
        ),
        SizedBox(height: 12),
        Text(
          'جاري التحميل...',
          style: TextStyle(
            fontFamily: 'cairo',
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: _content,
          ),
        ),
      ],
    );
  }

  Widget _buildError({required Key key}) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'تعذر تحميل مواقيت الصلاة',
          style: TextStyle(
            fontFamily: 'cairo',
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: _content,
          ),
        ),
        const SizedBox(height: 8),
        GestureDetector(
          onTap: () => ref.read(prayerTimesProvider.notifier).refresh(),
          child: const Text(
            'إعادة المحاولة',
            style: TextStyle(
              fontFamily: 'cairo',
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: _accent,
              decoration: TextDecoration.underline,
              decorationColor: _accent,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildReady({required Key key, PrayerTimeModel? data}) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _prayerName ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'cairo',
                      fontSize: 28,
                      height: 1.3,
                      fontWeight: FontWeight.bold,
                      color: _accent,
                    ),
                  ),
                  // Says what the number beside it is counting. During the
                  // Iqamah window the countdown runs *up* from the Adhan, in
                  // red — which, unlabelled, read as a timer that had broken.
                  Text(
                    _isAdhanPhase ? 'المتبقي على الأذان' : 'مضى على الأذان',
                    style: const TextStyle(
                      fontFamily: 'cairo',
                      fontSize: 12,
                      height: 1.5,
                      color: AppColors.label,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // scaleDown: eight wide digits beside a prayer name don't fit a
            // 320dp phone at the 1.3x text-scale ceiling, and the countdown
            // is the one thing on this card that must never clip.
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerEnd,
                child: CountdownTimer(
                  onFinish: () {},
                  onPrayerInfo: _handlePrayerInfo,
                  style: const TextStyle(
                    fontFamily: 'cairo',
                    fontSize: 34,
                    height: 1.2,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
        if (data != null) ...[
          const SizedBox(height: 16),
          const Hairline(),
          const SizedBox(height: 14),
          _buildDayStrip(data),
        ],
      ],
    );
  }

  /// The whole day at a glance: five columns divided by short rules.
  ///
  /// Home used to answer "what's next" and nothing else — seeing any other
  /// time meant changing tabs. Which column is current comes from the same
  /// [CountdownTimer] callback as the name above, so the strip and the
  /// countdown cannot disagree about what "next" means.
  Widget _buildDayStrip(PrayerTimeModel data) {
    final names = _prayerTimeKeys.keys.toList();
    final current = names.indexOf(_prayerName ?? '');

    return Row(
      children: [
        for (var i = 0; i < names.length; i++) ...[
          if (i > 0)
            const Hairline(
              axis: Axis.vertical,
              length: 30,
              fade: HairlineFade.both,
            ),
          Expanded(
            child: _DayStripCell(
              name: names[i],
              time: _stripTimeFormat.format(_timeOf(names[i], data)!),
              isCurrent: i == current,
              isPassed: current >= 0 && i < current,
            ),
          ),
        ],
      ],
    );
  }
}

class _DayStripCell extends StatelessWidget {
  final String name;
  final String time;
  final bool isCurrent;
  final bool isPassed;

  const _DayStripCell({
    required this.name,
    required this.time,
    required this.isCurrent,
    required this.isPassed,
  });

  @override
  Widget build(BuildContext context) {
    // Same three states, same tiers, as a row on the prayer list: accent for
    // the current one, the `label` tier for ones already passed.
    final nameColor =
        isCurrent
            ? AppColors.accent
            : (isPassed ? AppColors.label : AppColors.body);
    final timeColor =
        isCurrent
            ? AppColors.accent
            : (isPassed ? AppColors.label : AppColors.secondary);

    return Semantics(
      label: '$name، الساعة $time',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          // One scaleDown for the pair, so a narrow column shrinks the name
          // and its time together instead of clipping whichever is wider.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontFamily: 'cairo',
                    fontSize: 12,
                    height: 1.5,
                    fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                    color: nameColor,
                  ),
                ),
                Text(
                  time,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontFamily: 'cairo',
                    fontSize: 14,
                    height: 1.5,
                    fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w600,
                    color: timeColor,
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

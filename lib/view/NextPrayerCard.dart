import 'dart:async';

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
    final name = _prayerName;
    final adhanAt = name == null || data == null ? null : _timeOf(name, data);

    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    name ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'cairo',
                      fontSize: 30,
                      height: 1.25,
                      fontWeight: FontWeight.bold,
                      color: _accent,
                    ),
                  ),
                  // The time it's counting to, so the card answers "when?" as
                  // well as "how long?" without reading the strip below.
                  if (adhanAt != null)
                    Text(
                      'الأذان ${_stripTimeFormat.format(adhanAt)}',
                      maxLines: 1,
                      style: const TextStyle(
                        fontFamily: 'cairo',
                        fontSize: 14,
                        height: 1.5,
                        fontWeight: FontWeight.w600,
                        color: _muted,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // scaleDown: the countdown is the one thing on this card
                  // that must never clip, at the 1.3x text-scale ceiling on a
                  // 320dp phone included.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: CountdownTimer(
                      onFinish: () {},
                      onPrayerInfo: _handlePrayerInfo,
                      style: const TextStyle(
                        fontFamily: 'cairo',
                        fontSize: 38,
                        height: 1.15,
                        fontWeight: FontWeight.bold,
                      ),
                      secondsStyle: const TextStyle(
                        fontFamily: 'cairo',
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  // Labels the number it sits under. During the Iqamah window
                  // the count runs *up* from the Adhan, in red — which,
                  // unlabelled, read as a timer that had broken.
                  Text(
                    _isAdhanPhase ? 'المتبقي على الأذان' : 'مضى على الأذان',
                    maxLines: 1,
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
          ],
        ),
        if (data != null && name != null) ...[
          const SizedBox(height: 14),
          _IntervalProgress(
            data: data,
            prayerName: name,
            isAdhanPhase: _isAdhanPhase,
          ),
        ],
        if (data != null) ...[
          const SizedBox(height: 16),
          const Hairline(),
          const SizedBox(height: 12),
          _buildDayStrip(data),
        ],
      ],
    );
  }

  /// The whole day at a glance: five columns divided by short rules, the
  /// current one set on a tinted tile.
  ///
  /// Which column is current comes from the same [CountdownTimer] callback
  /// as the name above, so the strip and the countdown cannot disagree about
  /// what "next" means.
  Widget _buildDayStrip(PrayerTimeModel data) {
    final names = _prayerTimeKeys.keys.toList();
    final current = names.indexOf(_prayerName ?? '');

    return Row(
      children: [
        for (var i = 0; i < names.length; i++) ...[
          if (i > 0)
            // No rule against the tile: its own edge already separates it.
            i == current || i - 1 == current
                ? const SizedBox(width: 1)
                : const Hairline(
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

/// How far through the wait we are: from the previous prayer to this one
/// while counting down, or through the Iqamah window after the Adhan.
///
/// Recomputed every 15 seconds — at the width of a phone that is well under a
/// pixel of travel for any gap between two prayers — and eased between, so
/// it creeps rather than jumps. Pauses with the tab like the countdown does.
class _IntervalProgress extends StatefulWidget {
  final PrayerTimeModel data;
  final String prayerName;
  final bool isAdhanPhase;

  const _IntervalProgress({
    required this.data,
    required this.prayerName,
    required this.isAdhanPhase,
  });

  @override
  State<_IntervalProgress> createState() => _IntervalProgressState();
}

class _IntervalProgressState extends State<_IntervalProgress> {
  static const _order = ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء'];

  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    _timer = null;
    if (TickerMode.valuesOf(context).enabled) {
      _timer = Timer.periodic(
        const Duration(seconds: 15),
        (_) => setState(() {}),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  DateTime _timeOf(String name) => switch (name) {
    'الفجر' => widget.data.fajer,
    'الظهر' => widget.data.dhuhr,
    'العصر' => widget.data.asr,
    'المغرب' => widget.data.maghrib,
    _ => widget.data.isha,
  };

  /// The last time [name]'s HH:mm came round at or before [now].
  static DateTime _lastAt(DateTime t, DateTime now) {
    var at = DateTime(now.year, now.month, now.day, t.hour, t.minute);
    if (at.isAfter(now)) at = at.subtract(const Duration(days: 1));
    return at;
  }

  double _fraction(DateTime now) {
    final i = _order.indexOf(widget.prayerName);
    if (i < 0) return 0;
    final DateTime start;
    final DateTime end;
    if (widget.isAdhanPhase) {
      // Counting down: from the previous prayer's Adhan to this one's.
      final at = _lastAt(_timeOf(widget.prayerName), now);
      end = at.isBefore(now) ? at.add(const Duration(days: 1)) : at;
      start = _lastAt(_timeOf(_order[(i + 4) % 5]), now);
    } else {
      // The Iqamah window: 15 minutes after Maghrib, 30 after the others —
      // the same rule as the countdown.
      start = _lastAt(_timeOf(widget.prayerName), now);
      end = start.add(
        Duration(minutes: widget.prayerName == 'المغرب' ? 15 : 30),
      );
    }
    final total = end.difference(start).inSeconds;
    if (total <= 0) return 0;
    return (now.difference(start).inSeconds / total).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final fraction = _fraction(DateTime.now());
    final colors =
        widget.isAdhanPhase
            ? const [AppColors.accentDeep, AppColors.accent]
            : const [AppColors.dangerDeep, AppColors.danger];
    return ExcludeSemantics(
      child: SizedBox(
        height: 4,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.barFill,
            borderRadius: BorderRadius.circular(2),
          ),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: fraction),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder:
                (context, value, _) => Align(
                  // RTL: fills from the reading start, toward the countdown.
                  alignment: AlignmentDirectional.centerStart,
                  child: FractionallySizedBox(
                    widthFactor: value,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(2),
                        gradient: LinearGradient(
                          begin: AlignmentDirectional.centerStart,
                          end: AlignmentDirectional.centerEnd,
                          colors: colors,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: colors.last.withValues(alpha: .45),
                            blurRadius: 6,
                          ),
                        ],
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
      selected: isCurrent,
      child: ExcludeSemantics(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          // The accent's soft fill tier: "related to the active item",
          // never a filled pill (that means "selected tab").
          decoration:
              isCurrent
                  ? BoxDecoration(
                    color: AppColors.accentFillSoft,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.accentBorderSoft),
                  )
                  : null,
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

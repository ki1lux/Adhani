import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:myadhan/model/dhikr.dart';
import 'package:myadhan/providers/adhkar_provider.dart';
import 'package:myadhan/services/adhkar_progress.dart';
import 'package:myadhan/theme/app_colors.dart';
import 'package:myadhan/view/AdhkarWidgets.dart';
import 'package:myadhan/view/AppBackground.dart';
import 'package:myadhan/view/AppOrnaments.dart';

/// Reads one category, one dhikr at a time, with a counter.
///
/// Tapping the card or the ring counts once; when a dhikr reaches its count
/// the reader moves on to the next one by itself, so a whole category can be
/// read with one thumb and without looking at the counter. Progress is saved
/// as it goes (`adhkarProgressProvider`), so leaving and coming back resumes
/// at the first dhikr not yet finished.
class AdhkarReaderScreen extends ConsumerStatefulWidget {
  final AdhkarCategory category;

  /// For [AdhkarCategory.afterPrayer]: the prayer just prayed. It picks the
  /// counts (the Quls are thrice after Fajr and Maghrib) and which adhkar
  /// belong (some are only for those two).
  final int? prayerId;

  const AdhkarReaderScreen({super.key, required this.category, this.prayerId});

  @override
  ConsumerState<AdhkarReaderScreen> createState() => _AdhkarReaderScreenState();
}

class _AdhkarReaderScreenState extends ConsumerState<AdhkarReaderScreen> {
  PageController? _pages;
  int _index = 0;

  /// The completion view is up. Set when the last count lands (after a beat,
  /// so the ring is seen to close), or straight away when the category was
  /// already finished today.
  bool _finished = false;
  Timer? _advance;

  String get _session => AdhkarDay.sessionKey(widget.category, widget.prayerId);

  @override
  void dispose() {
    _advance?.cancel();
    _pages?.dispose();
    super.dispose();
  }

  /// Positions the reader the first time the adhkar are available.
  void _start(List<int> targets, AdhkarDay progress) {
    if (_pages != null) return;
    final firstOpen = List.generate(targets.length, (i) => i).firstWhere(
      (i) => progress.countAt(_session, i) < targets[i],
      orElse: () => -1,
    );
    _finished = firstOpen == -1 && targets.isNotEmpty;
    _index = firstOpen == -1 ? 0 : firstOpen;
    _pages = PageController(initialPage: _index);
  }

  void _goTo(int index) {
    final pages = _pages;
    if (pages == null || !pages.hasClients) return;
    pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _count(int i, List<int> targets) {
    final progress = ref.read(adhkarProgressProvider);
    final current = progress.countAt(_session, i);
    final target = targets[i];

    // Already finished: a tap means "go on".
    if (current >= target) {
      final next = _nextOpen(targets, progress, after: i);
      if (next != null) _goTo(next);
      return;
    }

    final value = current + 1;
    unawaited(
      ref.read(adhkarProgressProvider.notifier).setCount(_session, i, value),
    );

    final vibrate = ref.read(adhkarSettingsProvider).tasbihVibration;
    if (vibrate) {
      if (value >= target) {
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.selectionClick();
      }
    }

    if (value < target) return;
    _advance?.cancel();
    _advance = Timer(const Duration(milliseconds: 550), () {
      if (!mounted) return;
      final latest = ref.read(adhkarProgressProvider);
      final next = _nextOpen(targets, latest, after: i);
      if (next == null) {
        setState(() => _finished = true);
        if (vibrate) HapticFeedback.heavyImpact();
      } else {
        _goTo(next);
      }
    });
  }

  /// The first unfinished dhikr after [after], wrapping round to the start;
  /// null when all are done.
  int? _nextOpen(List<int> targets, AdhkarDay progress, {required int after}) {
    for (var step = 1; step <= targets.length; step++) {
      final i = (after + step) % targets.length;
      if (progress.countAt(_session, i) < targets[i]) return i;
    }
    return null;
  }

  Future<void> _readAgain() async {
    await ref.read(adhkarProgressProvider.notifier).resetSession(_session);
    if (!mounted) return;
    setState(() {
      _finished = false;
      _index = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _pages?.jumpToPage(0));
  }

  @override
  Widget build(BuildContext context) {
    final sections = ref.watch(adhkarSectionsProvider).valueOrNull;
    final section = sections?[widget.category];
    final progress = ref.watch(adhkarProgressProvider);
    final settings = ref.watch(adhkarSettingsProvider);

    final title =
        widget.category == AdhkarCategory.afterPrayer && widget.prayerId != null
            ? 'أذكار بعد صلاة ${prayerNamesById[widget.prayerId]}'
            : (section?.title ?? '');

    Widget body;
    if (section == null) {
      body = const Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      );
    } else {
      final items = section.itemsFor(widget.prayerId);
      final targets = adhkarTargets(section, widget.prayerId);
      _start(targets, progress);
      body = AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        child:
            _finished
                ? _Completion(
                  key: const ValueKey('done'),
                  category: widget.category,
                  title: title,
                  onReadAgain: _readAgain,
                )
                : _reading(items, targets, progress, settings),
      );
    }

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
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Header(
                      title: title,
                      showFontButton: !_finished,
                      fontSize: settings.fontSize,
                      onFont:
                          () => ref
                              .read(adhkarSettingsProvider.notifier)
                              .setFontSize((settings.fontSize + 1) % 3),
                    ),
                    const SizedBox(height: 14),
                    Expanded(child: body),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _reading(
    List<Dhikr> items,
    List<int> targets,
    AdhkarDay progress,
    AdhkarSettings settings,
  ) {
    final total = items.length;
    final done = progress.completedIn(_session, targets);
    final index = math.min(_index, math.max(0, total - 1));
    final count = total == 0 ? 0 : progress.countAt(_session, index);
    final target = total == 0 ? 1 : targets[index];

    return Column(
      key: const ValueKey('reading'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'الذكر ${index + 1} من $total',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'cairo',
                  fontSize: 13,
                  color: AppColors.muted,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$done مكتملة',
              style: const TextStyle(
                fontFamily: 'cairo',
                fontSize: 13,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        AdhkarProgressBar(
          value: total == 0 ? 0 : done / total,
          semanticsLabel: '$done من $total مكتملة',
          height: 4,
        ),
        const SizedBox(height: 14),
        Expanded(
          child: PageView.builder(
            controller: _pages,
            itemCount: total,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder:
                (context, i) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: _DhikrCard(
                    dhikr: items[i],
                    target: targets[i],
                    fontSize: settings.textSizeFor(items[i].text.length),
                    onTap: () => _count(i, targets),
                  ),
                ),
          ),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            // The ring gives way first on a narrow phone; the step buttons
            // keep a usable width either side of it.
            final ring = (constraints.maxWidth - 2 * 76).clamp(96.0, 140.0);
            return Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _StepButton(
                      label: 'السابق',
                      forward: false,
                      onPressed: index > 0 ? () => _goTo(index - 1) : null,
                    ),
                  ),
                ),
                _CounterRing(
                  size: ring,
                  count: count,
                  target: target,
                  onTap: total == 0 ? null : () => _count(index, targets),
                ),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: _StepButton(
                      label: 'التالي',
                      forward: true,
                      onPressed:
                          index < total - 1 ? () => _goTo(index + 1) : null,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        const Text(
          'اضغط البطاقة أو الدائرة لكل مرة، ويمضي التطبيق إلى الذكر التالي وحده',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'cairo',
            fontSize: 11.5,
            height: 1.5,
            color: AppColors.label,
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  final String title;
  final bool showFontButton;
  final int fontSize;
  final VoidCallback onFont;

  const _Header({
    required this.title,
    required this.showFontButton,
    required this.fontSize,
    required this.onFont,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _SquareButton(
          tooltip: 'رجوع',
          onPressed: () => Navigator.of(context).maybePop(),
          child: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: AppColors.secondary,
          ),
        ),
        Expanded(
          child: Semantics(
            header: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  title,
                  maxLines: 1,
                  style: const TextStyle(
                    fontFamily: 'cairo',
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: AppColors.heading,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (showFontButton)
          _SquareButton(
            tooltip:
                'حجم الخط: ${AdhkarSettings.fontSizeLabels[fontSize]}، اضغط للتغيير',
            onPressed: onFont,
            child: Text(
              'أ${['−', '', '+'][fontSize]}',
              style: const TextStyle(
                fontFamily: 'cairo',
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.secondary,
              ),
            ),
          )
        else
          const SizedBox(width: 44),
      ],
    );
  }
}

class _SquareButton extends StatelessWidget {
  final String tooltip;
  final VoidCallback onPressed;
  final Widget child;

  const _SquareButton({
    required this.tooltip,
    required this.onPressed,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.barFill,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          side: BorderSide(color: AppColors.hairline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(width: 44, height: 44, child: Center(child: child)),
        ),
      ),
    );
  }
}

String _repeatLabel(int n) => switch (n) {
  1 => 'مرة واحدة',
  2 => 'مرتان',
  3 => 'ثلاث مرات',
  4 => 'أربع مرات',
  7 => 'سبع مرات',
  10 => 'عشر مرات',
  100 => 'مئة مرة',
  <= 10 => '$n مرات',
  _ => '$n مرة',
};

class _DhikrCard extends StatelessWidget {
  final Dhikr dhikr;
  final int target;
  final double fontSize;
  final VoidCallback onTap;

  const _DhikrCard({
    required this.dhikr,
    required this.target,
    required this.fontSize,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardFill,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(24)),
        side: BorderSide(color: AppColors.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        // The whole card counts, so the ripple would flash on every one of a
        // hundred taps; the ring's own fill is the feedback instead.
        splashFactory: NoSplash.splashFactory,
        highlightColor: AppColors.cardFill,
        // One scroll for the whole card — the virtue and source too — so a
        // long dhikr on a short phone at large text scrolls instead of
        // squeezing the text to nothing.
        child: LayoutBuilder(
          builder:
              (context, constraints) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: math.max(0, constraints.maxHeight - 30),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.outline),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 3,
                            ),
                            child: Text(
                              _repeatLabel(target),
                              style: const TextStyle(
                                fontFamily: 'cairo',
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.secondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Text(
                          dhikr.text,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'cairo',
                            fontSize: fontSize,
                            height: 2.0,
                            fontWeight: FontWeight.w600,
                            color: AppColors.heading,
                          ),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Hairline(),
                          const SizedBox(height: 10),
                          if (dhikr.virtue != null) ...[
                            Text(
                              dhikr.virtue!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontFamily: 'cairo',
                                fontSize: 13,
                                height: 1.6,
                                color: AppColors.secondary,
                              ),
                            ),
                            const SizedBox(height: 4),
                          ],
                          Text(
                            dhikr.source,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'cairo',
                              fontSize: 11.5,
                              color: AppColors.label,
                            ),
                          ),
                        ],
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

class _StepButton extends StatelessWidget {
  final String label;
  final bool forward;
  final VoidCallback? onPressed;

  const _StepButton({
    required this.label,
    required this.forward,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    // chevron_right mirrors under RTL into a left-pointing "onward" mark, and
    // chevron_left into a right-pointing "back" one.
    final icon = Icon(
      forward ? Icons.chevron_right_rounded : Icons.chevron_left_rounded,
      size: 20,
      color: AppColors.secondary,
    );
    return Opacity(
      opacity: onPressed == null ? 0.35 : 1,
      child: Material(
        type: MaterialType.transparency,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          side: BorderSide(color: AppColors.hairline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 72),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (!forward) icon,
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        style: const TextStyle(
                          fontFamily: 'cairo',
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.secondary,
                        ),
                      ),
                    ),
                  ),
                  if (forward) icon,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The big round counter: a ring that fills towards the count, and a check
/// in the success green once it is reached ("target reached" is exactly
/// what that hue means, DESIGN_IDENTITY.md §1e).
class _CounterRing extends StatelessWidget {
  final int count;
  final int target;
  final VoidCallback? onTap;

  const _CounterRing({
    required this.count,
    required this.target,
    this.onTap,
    this.size = 140,
  });

  final double size;

  /// The completion check is drawn at the full size.
  static const fullSize = 140.0;

  @override
  Widget build(BuildContext context) {
    final done = count >= target;
    return Semantics(
      button: true,
      label: done ? 'تمّ هذا الذكر' : 'عُدّ مرة، $count من $target',
      child: ExcludeSemantics(
        child: Material(
          type: MaterialType.transparency,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Ink(
              width: size,
              height: size,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  center: Alignment(0, -0.3),
                  colors: [AppColors.accentFillSoft, AppColors.cardFill],
                ),
              ),
              child: CustomPaint(
                painter: _RingPainter(
                  progress: target == 0 ? 0 : count / target,
                  color: done ? AppColors.success : AppColors.accent,
                ),
                // Scales down inside a smaller ring rather than spilling out.
                child: Padding(
                  padding: EdgeInsets.all(size * 0.16),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child:
                        done
                            ? const Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check_rounded,
                                  size: 44,
                                  color: AppColors.success,
                                ),
                                Text(
                                  'تمّ',
                                  style: TextStyle(
                                    fontFamily: 'cairo',
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.success,
                                  ),
                                ),
                              ],
                            )
                            : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '$count',
                                  style: const TextStyle(
                                    fontFamily: 'cairo',
                                    fontSize: 44,
                                    height: 1.15,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.heading,
                                  ),
                                ),
                                Text(
                                  'من $target',
                                  style: const TextStyle(
                                    fontFamily: 'cairo',
                                    fontSize: 13,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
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

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color;

  const _RingPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 6.0;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.shortestSide / 2 - stroke / 2 - 1,
    );
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = AppColors.barFill,
    );
    final sweep = math.pi * 2 * progress.clamp(0.0, 1.0);
    if (sweep <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      // Counter-clockwise: the ring fills the way RTL text runs.
      -sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color;
}

/// "تقبّل الله منك" — and, for morning or evening, the offer of a reminder
/// for the other one: the moment someone has just finished is the moment
/// they are most likely to want it.
class _Completion extends ConsumerWidget {
  final AdhkarCategory category;
  final String title;
  final VoidCallback onReadAgain;

  const _Completion({
    super.key,
    required this.category,
    required this.title,
    required this.onReadAgain,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(adhkarSettingsProvider);
    final notifier = ref.read(adhkarSettingsProvider.notifier);
    final offer = switch (category) {
      AdhkarCategory.morning => (
        title: 'ذكّرني بأذكار المساء',
        subtitle: 'إشعار هادئ بعد العصر بـ 20 دقيقة',
        value: settings.eveningReminder,
        set: notifier.setEveningReminder,
      ),
      AdhkarCategory.evening => (
        title: 'ذكّرني بأذكار الصباح',
        subtitle: 'إشعار هادئ بعد الفجر بـ 20 دقيقة',
        value: settings.morningReminder,
        set: notifier.setMorningReminder,
      ),
      _ => null,
    };

    return LayoutBuilder(
      builder:
          (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 32),
                    Center(
                      child: Container(
                        width: _CounterRing.fullSize,
                        height: _CounterRing.fullSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.success,
                            width: 6,
                          ),
                          gradient: RadialGradient(
                            colors: [
                              AppColors.success.withValues(alpha: 0.16),
                              AppColors.cardFill,
                            ],
                          ),
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          size: 60,
                          color: AppColors.success,
                          semanticLabel: 'تمّت',
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Center(
                      child: SilverText(
                        'تقبّل الله منك',
                        style: TextStyle(
                          fontFamily: 'cairo',
                          fontSize: 28,
                          height: 1.4,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      'أتممت $title لهذا اليوم',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'cairo',
                        fontSize: 15,
                        color: AppColors.secondary,
                      ),
                    ),
                    if (offer != null) ...[
                      const SizedBox(height: 28),
                      const HairlineHeading('التالي'),
                      const SizedBox(height: 12),
                      AppPanel(
                        children: [
                          MergeSemantics(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(8, 10, 16, 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          offer.title,
                                          style: const TextStyle(
                                            fontFamily: 'cairo',
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.body,
                                          ),
                                        ),
                                        Text(
                                          offer.subtitle,
                                          style: const TextStyle(
                                            fontFamily: 'cairo',
                                            fontSize: 12,
                                            color: AppColors.label,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Switch(
                                    value: offer.value,
                                    onChanged: offer.set,
                                    activeThumbColor: AppColors.accent,
                                    activeTrackColor: AppColors.accentFill,
                                    inactiveThumbColor: AppColors.faint,
                                    inactiveTrackColor: AppColors.cardBorder,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const Spacer(),
                    const SizedBox(height: 24),
                    TextButton(
                      onPressed: onReadAgain,
                      style: TextButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                        foregroundColor: AppColors.secondary,
                      ),
                      child: const Text(
                        'إعادة القراءة',
                        style: TextStyle(
                          fontFamily: 'cairo',
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Material(
                      color: AppColors.accentFill,
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.all(Radius.circular(12)),
                        side: BorderSide(color: AppColors.accentBorder),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => Navigator.of(context).maybePop(),
                        child: const SizedBox(
                          height: 52,
                          child: Center(
                            child: Text(
                              'العودة إلى الأذكار',
                              style: TextStyle(
                                fontFamily: 'cairo',
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.body,
                              ),
                            ),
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

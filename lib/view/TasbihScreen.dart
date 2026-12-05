import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:myadhan/providers/adhkar_provider.dart';
import 'package:myadhan/theme/app_colors.dart';
import 'package:myadhan/view/AppBackground.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A free tasbih counter.
///
/// The disc is the app's light "arch" surface — the same one Home's clock
/// sits on — with 33 bead marks round its edge that fill as the count grows.
/// The whole disc is the button. Where the count stood (phrase, count, round,
/// target) is kept, so leaving mid-round and coming back carries on.
class TasbihScreen extends ConsumerStatefulWidget {
  const TasbihScreen({super.key});

  @override
  ConsumerState<TasbihScreen> createState() => _TasbihScreenState();
}

class _TasbihScreenState extends ConsumerState<TasbihScreen> {
  static const _stateKey = 'tasbih_state';

  static const phrases = [
    'سبحان الله',
    'الحمد لله',
    'الله أكبر',
    'لا إله إلا الله',
    'أستغفر الله',
  ];

  /// 0 means no limit.
  static const targets = [33, 100, 0];

  int _phrase = 0;
  int _count = 0;
  int _rounds = 0;
  int _target = 33;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_stateKey);
    if (raw == null || !mounted) return;
    try {
      final s = jsonDecode(raw) as Map<String, dynamic>;
      setState(() {
        _phrase = (s['phrase'] as int? ?? 0).clamp(0, phrases.length - 1);
        _count = s['count'] as int? ?? 0;
        _rounds = s['rounds'] as int? ?? 0;
        final t = s['target'] as int? ?? 33;
        _target = targets.contains(t) ? t : 33;
      });
    } catch (_) {
      // A corrupt value only loses an unfinished round.
    }
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _stateKey,
      jsonEncode({
        'phrase': _phrase,
        'count': _count,
        'rounds': _rounds,
        'target': _target,
      }),
    );
  }

  void _tap() {
    final vibrate = ref.read(adhkarSettingsProvider).tasbihVibration;
    final next = _count + 1;
    final roundDone = _target > 0 && next >= _target;
    setState(() {
      if (roundDone) {
        _count = 0;
        _rounds++;
      } else {
        _count = next;
      }
    });
    if (vibrate) {
      if (roundDone) {
        HapticFeedback.heavyImpact();
      } else {
        HapticFeedback.selectionClick();
      }
    }
    unawaited(ref.read(adhkarProgressProvider.notifier).addTasbih(1));
    unawaited(_save());
  }

  void _reset() {
    setState(() {
      _count = 0;
      _rounds = 0;
    });
    unawaited(_save());
  }

  void _setPhrase(int i) {
    if (i == _phrase) return;
    setState(() {
      _phrase = i;
      _count = 0;
      _rounds = 0;
    });
    unawaited(_save());
  }

  void _setTarget(int t) {
    if (t == _target) return;
    setState(() {
      _target = t;
      _count = 0;
      _rounds = 0;
    });
    unawaited(_save());
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(adhkarProgressProvider).tasbih;
    final finite = _target > 0;
    final roundTotal = finite ? _rounds * _target + _count : _count;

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
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        _IconSquare(
                          tooltip: 'رجوع',
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: Icons.arrow_back_ios_new_rounded,
                        ),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: const Text(
                              'المسبحة',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'cairo',
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                                color: AppColors.heading,
                              ),
                            ),
                          ),
                        ),
                        _IconSquare(
                          tooltip: 'تصفير العدّاد',
                          onPressed: _reset,
                          icon: Icons.restart_alt_rounded,
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    // One scrolling line, not a wrap: on a small phone at
                    // large text five chips took three rows from the disc.
                    SizedBox(
                      height: 40,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: phrases.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder:
                            (_, i) => _Choice(
                              label: phrases[i],
                              selected: i == _phrase,
                              onTap: () => _setPhrase(i),
                            ),
                      ),
                    ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final size = math
                              .min(
                                constraints.maxWidth,
                                constraints.maxHeight - 24,
                              )
                              .clamp(120.0, 300.0);
                          return Center(
                            child: _Disc(
                              size: size,
                              phrase: phrases[_phrase],
                              count: _count,
                              target: _target,
                              onTap: _tap,
                            ),
                          );
                        },
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.cardFill,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: AppColors.hairline),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: IntrinsicHeight(
                          child: Row(
                            children: [
                              _Stat(
                                value: finite ? '${_rounds + 1}' : '—',
                                label: 'الدورة',
                              ),
                              const VerticalDivider(
                                width: 1,
                                color: AppColors.hairline,
                              ),
                              _Stat(value: '$roundTotal', label: 'هذا الذكر'),
                              const VerticalDivider(
                                width: 1,
                                color: AppColors.hairline,
                              ),
                              _Stat(value: '$today', label: 'اليوم'),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Semantics(
                      label: 'العدد في الدورة',
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.barFill,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.hairline),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Row(
                            children: [
                              for (final t in targets)
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    child: _Choice(
                                      label: t == 0 ? 'بلا حدّ' : '$t',
                                      selected: t == _target,
                                      onTap: () => _setTarget(t),
                                      radius: 9,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _IconSquare extends StatelessWidget {
  final String tooltip;
  final VoidCallback onPressed;
  final IconData icon;

  const _IconSquare({
    required this.tooltip,
    required this.onPressed,
    required this.icon,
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
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, size: 19, color: AppColors.secondary),
          ),
        ),
      ),
    );
  }
}

/// A selectable chip: tinted in the accent when chosen — outlined, not
/// filled, since a filled pill means the nav bar's current tab.
class _Choice extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double radius;

  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
    this.radius = 12,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? AppColors.accentFillSoft : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(
            color: selected ? AppColors.accentBorder : AppColors.hairline,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: selected ? AppColors.accent : AppColors.secondary,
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

class _Stat extends StatelessWidget {
  final String value;
  final String label;

  const _Stat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: const TextStyle(
              fontFamily: 'cairo',
              fontSize: 20,
              height: 1.3,
              fontWeight: FontWeight.w700,
              color: AppColors.heading,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'cairo',
              fontSize: 11.5,
              color: AppColors.label,
            ),
          ),
        ],
      ),
    );
  }
}

class _Disc extends StatelessWidget {
  final double size;
  final String phrase;
  final int count;
  final int target;
  final VoidCallback onTap;

  const _Disc({
    required this.size,
    required this.phrase,
    required this.count,
    required this.target,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final finite = target > 0;
    return Semantics(
      button: true,
      label: '$phrase، اضغط للعدّ، $count${finite ? ' من $target' : ''}',
      child: ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: AppColors.scrim.withValues(alpha: 0.45),
                blurRadius: 40,
                offset: const Offset(0, 18),
              ),
            ],
          ),
          child: Material(
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: Ink(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppColors.archTop,
                    AppColors.archMid,
                    AppColors.archBottom,
                  ],
                ),
              ),
              child: InkWell(
                onTap: onTap,
                splashColor: AppColors.onLight.withValues(alpha: 0.06),
                highlightColor: AppColors.onLight.withValues(alpha: 0.04),
                child: CustomPaint(
                  painter: _BeadsPainter(
                    filled:
                        finite
                            ? (count / target * _BeadsPainter.beads).round()
                            : count % _BeadsPainter.beads,
                  ),
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.all(size * 0.16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              phrase,
                              style: const TextStyle(
                                fontFamily: 'cairo',
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: AppColors.onLightSecondary,
                              ),
                            ),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '$count',
                              style: TextStyle(
                                fontFamily: 'cairo',
                                fontSize: size * 0.25,
                                height: 1.15,
                                fontWeight: FontWeight.w800,
                                color: AppColors.onLight,
                              ),
                            ),
                          ),
                          Text(
                            finite ? 'من $target' : 'بلا حدّ',
                            style: const TextStyle(
                              fontFamily: 'cairo',
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.onLightSecondary,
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
      ),
    );
  }
}

/// 33 bead marks round the disc's edge, the first [filled] in the dial ink,
/// running counter-clockwise from the top — the way RTL text runs.
class _BeadsPainter extends CustomPainter {
  static const beads = 33;

  final int filled;

  const _BeadsPainter({required this.filled});

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 18;
    final on = Paint()..color = AppColors.onLight;
    final off =
        Paint()..color = AppColors.onLightSecondary.withValues(alpha: 0.3);
    final bead = size.shortestSide * 0.016;
    for (var i = 0; i < beads; i++) {
      final angle = -math.pi / 2 - i * (math.pi * 2 / beads);
      final p = center + Offset(math.cos(angle), math.sin(angle)) * radius;
      canvas.drawCircle(p, bead, i < filled ? on : off);
    }
  }

  @override
  bool shouldRepaint(_BeadsPainter old) => old.filled != filled;
}

import 'package:flutter/material.dart';
import 'package:myadhan/theme/app_colors.dart';

/// Where the compass is in the calibration cycle.
///
/// A single "needs calibrating" flag was not enough to be useful. It told
/// someone to move their phone and then said nothing else — no sign the app
/// had noticed them doing it, and no word on whether it had worked. So the
/// motion felt like it was being ignored, and the only way to find out if the
/// compass was fixed was to guess.
enum CompassCalibrationState {
  /// Reading normally. Nothing is shown.
  ok,

  /// The heading is unreliable and the phone is sitting still — the user has
  /// to be asked.
  needed,

  /// Unreliable, but the phone is being swung around: the motion has been
  /// noticed and is being acted on. This is the acknowledgement that was
  /// missing.
  inProgress,

  /// It worked. Shown briefly, then it gets out of the way — a confirmation
  /// that never leaves is just clutter.
  calibrated,
}

/// Tells the user what the compass is doing about its own accuracy.
///
/// Its own widget rather than a method on `QiblaScreen` because it has broken
/// that screen twice — once by sitting inside a `FittedBox`, whose unbounded
/// constraints turned a `width: double.infinity` placeholder into a non-finite
/// transform and blanked the whole screen, and once by putting an unwrapped
/// `Text` in a `Row`, which overflowed rather than wrapping. Both are layout
/// faults invisible to the analyzer, and catching them needs a widget a test
/// can mount at a real width on its own.
class CompassCalibrationHint extends StatelessWidget {
  final CompassCalibrationState state;

  const CompassCalibrationHint({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final content = _contentFor(state);

    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      child: content == null
          // SizedBox.shrink, never `width: double.infinity` — this can
          // legitimately sit somewhere with unbounded width, where an infinite
          // placeholder is a crash rather than a layout quirk.
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
              child: Center(
                child: ConstrainedBox(
                  // Caps the line length so it wraps to two tidy lines on a
                  // phone and doesn't stretch across a tablet.
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Container(
                      // Keyed by state so the switcher cross-fades between
                      // messages instead of swapping the text underneath.
                      key: ValueKey(state),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.cardFill,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Directionality(
                        // Puts the leading icon at the start of the Arabic —
                        // its right — instead of stranding it on the left.
                        textDirection: TextDirection.rtl,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _Leading(content: content),
                            const SizedBox(width: 8),
                            // Flexible is load-bearing: without it the Row
                            // demands the text's full intrinsic width and
                            // overflows instead of wrapping.
                            Flexible(
                              child: Text(
                                content.message,
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  fontFamily: 'cairo',
                                  fontSize: 12,
                                  height: 1.45,
                                  fontWeight: FontWeight.w600,
                                  color: content.color.withValues(alpha: 0.95),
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
            ),
    );
  }

  /// One place that decides what each state says and looks like.
  static _HintContent? _contentFor(CompassCalibrationState state) {
    switch (state) {
      case CompassCalibrationState.ok:
        return null;
      case CompassCalibrationState.needed:
        return const _HintContent(
          message: 'دقة البوصلة ضعيفة — حرّك هاتفك على شكل ٨',
          icon: Icons.screen_rotation_alt_rounded,
          color: AppColors.warning,
        );
      case CompassCalibrationState.inProgress:
        return const _HintContent(
          message: 'جارٍ المعايرة… واصل تحريك الهاتف',
          icon: null, // a spinner instead, so the motion reads as registered
          color: AppColors.warning,
        );
      case CompassCalibrationState.calibrated:
        return const _HintContent(
          message: 'تمت معايرة البوصلة',
          icon: Icons.check_circle_rounded,
          color: AppColors.success,
        );
    }
  }
}

class _HintContent {
  final String message;
  final IconData? icon;
  final Color color;

  const _HintContent({
    required this.message,
    required this.icon,
    required this.color,
  });
}

/// The icon, or a spinner while calibration is under way.
class _Leading extends StatelessWidget {
  final _HintContent content;

  const _Leading({required this.content});

  @override
  Widget build(BuildContext context) {
    final icon = content.icon;
    if (icon != null) {
      return Icon(icon, size: 16, color: content.color.withValues(alpha: 0.9));
    }
    // Sized to match the icons exactly, so swapping between states doesn't
    // shift the text sideways.
    return SizedBox(
      width: 16,
      height: 16,
      child: CircularProgressIndicator(
        strokeWidth: 2,
        valueColor: AlwaysStoppedAnimation(
          content.color.withValues(alpha: 0.9),
        ),
      ),
    );
  }
}

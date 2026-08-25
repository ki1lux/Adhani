import 'package:flutter/material.dart';
import 'package:myadhan/theme/app_colors.dart';

/// Warns that the compass reading can't be trusted, and says what fixes it.
///
/// Its own widget rather than a method on `QiblaScreen` because it has now
/// broken that screen twice — once by sitting inside a `FittedBox`, whose
/// unbounded constraints turned a `width: double.infinity` placeholder into a
/// non-finite transform and took the whole screen down, and once by putting an
/// unwrapped `Text` in a `Row`, which overflowed instead of wrapping. Both are
/// layout faults, and layout faults are only catchable by rendering the thing
/// at a real width — which needs a widget a test can mount on its own.
///
/// Collapses to nothing when [visible] is false, so a healthy sensor shows no
/// trace of it.
class CompassCalibrationHint extends StatelessWidget {
  final bool visible;

  const CompassCalibrationHint({super.key, required this.visible});

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      child: !visible
          // SizedBox.shrink, never `width: double.infinity` — this widget can
          // legitimately be placed somewhere with unbounded width, and an
          // infinite placeholder there is a crash rather than a layout quirk.
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
              child: Center(
                child: ConstrainedBox(
                  // Caps the line length so the text wraps to two tidy lines on
                  // a phone rather than running edge to edge, and doesn't
                  // stretch across a tablet.
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      // The app's card idiom rather than a bare line of
                      // coloured text, which read as an error that had escaped
                      // its container.
                      color: AppColors.cardFill,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.cardBorder),
                    ),
                    child: Directionality(
                      // Puts the icon at the start of the Arabic text — its
                      // right — instead of stranding it on the left.
                      textDirection: TextDirection.rtl,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.screen_rotation_alt_rounded,
                            size: 16,
                            color: AppColors.warning.withValues(alpha: 0.9),
                          ),
                          const SizedBox(width: 8),
                          // Flexible is the whole fix: without it the Row
                          // demanded the text's full intrinsic width and
                          // overflowed the screen rather than wrapping.
                          Flexible(
                            child: Text(
                              'دقة البوصلة ضعيفة — حرّك هاتفك على شكل ٨',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontFamily: 'cairo',
                                fontSize: 12,
                                height: 1.45,
                                fontWeight: FontWeight.w600,
                                color: AppColors.warning.withValues(alpha: 0.95),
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

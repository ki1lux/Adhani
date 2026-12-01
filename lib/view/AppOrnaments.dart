import 'package:flutter/material.dart';
import 'package:myadhan/theme/app_colors.dart';

/// Adhani's printed-poster vocabulary: ruled headings, outlined pill titles,
/// notched tag chips and grouped panels.
///
/// These are the shared pieces every screen composes its structure from, so a
/// heading on Settings and a heading on the prayer list are the same object
/// rather than two lookalikes. They carry no colour of their own — everything
/// comes from [AppColors] — and none of them animate, so they are safe to
/// drop next to the continuously-repainting clock, countdown and compass.

/// A ruled line that fades out toward one or both ends.
///
/// Fading rather than hard-stopped: a full-width solid rule reads as a box
/// edge, while one that dissolves reads as a mark on the page.
class Hairline extends StatelessWidget {
  /// Which end is solid. [HairlineFade.both] dissolves at both ends.
  final HairlineFade fade;
  final Axis axis;
  final Color color;

  /// Length along [axis]; null fills the available space.
  final double? length;

  const Hairline({
    super.key,
    this.fade = HairlineFade.both,
    this.axis = Axis.horizontal,
    this.color = AppColors.hairline,
    this.length,
  });

  @override
  Widget build(BuildContext context) {
    final clear = color.withValues(alpha: 0);
    final colors = switch (fade) {
      HairlineFade.both => [clear, color, clear],
      HairlineFade.start => [clear, color],
      HairlineFade.end => [color, clear],
      HairlineFade.none => [color, color],
    };
    final horizontal = axis == Axis.horizontal;
    return SizedBox(
      width: horizontal ? length : 1,
      height: horizontal ? 1 : length,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            // Directional, so "start" means the reading-start edge under
            // either text direction.
            begin:
                horizontal
                    ? AlignmentDirectional.centerStart
                    : Alignment.topCenter,
            end:
                horizontal
                    ? AlignmentDirectional.centerEnd
                    : Alignment.bottomCenter,
            colors: colors,
          ),
        ),
      ),
    );
  }
}

enum HairlineFade { both, start, end, none }

/// Display text in the app's "silver ink": white easing into the secondary
/// tier, top to bottom.
///
/// The gradient is two existing text tokens, not a new colour — it only
/// gives large headings the slight metallic falloff a flat white lacks.
class SilverText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final TextAlign? textAlign;
  final TextDirection? textDirection;

  /// What a screen reader should say instead of [text]. Display headings are
  /// stretched with tatweel (ـ), which is a typographic elongation and not
  /// part of the word.
  final String? semanticsLabel;

  const SilverText(
    this.text, {
    super.key,
    required this.style,
    this.textAlign,
    this.textDirection,
    this.semanticsLabel,
  });

  @override
  Widget build(BuildContext context) {
    // A ShaderMask composites its child through an offscreen layer every
    // time anything in its paint layer repaints. On the Qibla screen that
    // layer is the one the compass dirties on every heading change, so the
    // title gets a boundary of its own and is rasterized once.
    return RepaintBoundary(
      child: ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback:
            (bounds) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [AppColors.heading, AppColors.secondary],
            ).createShader(bounds),
        child: Text(
          text,
          textAlign: textAlign,
          textDirection: textDirection,
          semanticsLabel: semanticsLabel,
          maxLines: 1,
          // The shader replaces the colour, but the glyphs still need an
          // opaque one to mask against.
          style: style.copyWith(color: AppColors.heading),
        ),
      ),
    );
  }
}

/// A centred heading flanked by two hairlines that fade away from it.
///
/// The app's section break. Replaces the bare faded divider screens used to
/// draw between a header and its list: the rule now says what it introduces.
class HairlineHeading extends StatelessWidget {
  final String text;

  /// Plain reading of [text] when it carries tatweel — see [SilverText].
  final String? semanticsLabel;
  final double fontSize;
  final FontWeight fontWeight;

  /// Screen titles use the silver gradient; in-page section headings stay in
  /// the flat `secondary` tier so they don't compete with it.
  final bool display;

  const HairlineHeading(
    this.text, {
    super.key,
    this.semanticsLabel,
    this.fontSize = 14,
    this.fontWeight = FontWeight.w600,
    this.display = false,
  });

  /// A screen's own title: larger, heavier, silver.
  const HairlineHeading.title(
    this.text, {
    super.key,
    this.semanticsLabel,
  }) : fontSize = 24,
       fontWeight = FontWeight.w700,
       display = true;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontFamily: 'cairo',
      fontSize: fontSize,
      fontWeight: fontWeight,
      height: 1.3,
      color: AppColors.secondary,
    );
    final label =
        display
            ? SilverText(text, style: style, semanticsLabel: semanticsLabel)
            : Text(
              text,
              maxLines: 1,
              semanticsLabel: semanticsLabel,
              style: style,
            );
    return Semantics(
      header: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // A heading is one line by definition. At the 1.3x text-scale
          // ceiling on a 320dp phone it has to shrink rather than squeeze the
          // rules out of the row, so its width is capped to leave each rule
          // at least [_minRule] and it scales down inside that cap.
          final maxLabel = (constraints.maxWidth - 2 * (_gap + _minRule))
              .clamp(0.0, double.infinity);
          return Row(
            children: [
              const Expanded(child: Hairline(fade: HairlineFade.start)),
              const SizedBox(width: _gap),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxLabel),
                child: FittedBox(fit: BoxFit.scaleDown, child: label),
              ),
              const SizedBox(width: _gap),
              const Expanded(child: Hairline(fade: HairlineFade.end)),
            ],
          );
        },
      ),
    );
  }

  static const _gap = 14.0;
  static const _minRule = 20.0;
}

/// An outlined pill carrying a section's title, optionally numbered.
///
/// Outlined, never filled: a filled pill in this app means "selected" (the
/// nav bar) and this is only a label. The number is set in the quieter label
/// tier so it orders the sections without competing with their names.
class PillHeading extends StatelessWidget {
  final String text;
  final int? number;

  const PillHeading(this.text, {super.key, this.number});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      label: text,
      child: ExcludeSemantics(
        child: Center(
          child: DecoratedBox(
            decoration: const ShapeDecoration(
              color: AppColors.cardFill,
              shape: StadiumBorder(side: BorderSide(color: AppColors.outline)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (number != null) ...[
                    Text(
                      // No direction override: under RTL the bidi algorithm
                      // already sets the full stop on the reading-end side of
                      // the digit, which is where it belongs.
                      '$number.',
                      style: const TextStyle(
                        fontFamily: 'cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.label,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'cairo',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        height: 1.4,
                        color: AppColors.body,
                      ),
                    ),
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

/// A small meta tag — a date, a place, a method — with a tick on its
/// reading-start corner.
///
/// For facts that describe the screen rather than belong to its main content.
/// The tick is a registration mark and nothing more, so it is drawn in the
/// silver `muted` tier and **not** in the accent: accent means "active / next
/// / on" (DESIGN_IDENTITY.md §1c), and these tags sit right beside the
/// next-prayer highlight, where an always-on accent mark would dilute it.
class TagChip extends StatelessWidget {
  final String text;
  final Widget? icon;

  /// Numeric content (a clock time) that must not be reordered by the
  /// ambient RTL direction.
  final bool ltrText;

  const TagChip(this.text, {super.key, this.icon, this.ltrText = false});

  static const _radius = 12.0;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _CornerTickPainter(
        radius: _radius,
        color: AppColors.muted,
        rtl: Directionality.of(context) == TextDirection.rtl,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.barFill,
          borderRadius: BorderRadius.circular(_radius),
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[icon!, const SizedBox(width: 6)],
              Flexible(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: ltrText ? TextDirection.ltr : null,
                  style: const TextStyle(
                    fontFamily: 'cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    height: 1.5,
                    color: AppColors.secondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Strokes the chip's top reading-start corner: the arc plus a short run
/// along each adjoining side.
class _CornerTickPainter extends CustomPainter {
  final double radius;
  final Color color;
  final bool rtl;

  const _CornerTickPainter({
    required this.radius,
    required this.color,
    required this.rtl,
  });

  /// How far the tick continues past the arc along each side.
  static const _run = 5.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < radius * 2 || size.height < radius * 2) return;

    // Inset by half the stroke so the tick sits on the chip's border rather
    // than straddling its edge and getting clipped.
    const inset = 0.75;
    final r = radius - inset;
    final path = Path();
    if (rtl) {
      final right = size.width - inset;
      path
        ..moveTo(right - r - _run, inset)
        ..lineTo(right - r, inset)
        ..arcToPoint(Offset(right, inset + r), radius: Radius.circular(r))
        ..lineTo(right, inset + r + _run);
    } else {
      path
        ..moveTo(inset + r + _run, inset)
        ..lineTo(inset + r, inset)
        ..arcToPoint(
          Offset(inset, inset + r),
          radius: Radius.circular(r),
          clockwise: false,
        )
        ..lineTo(inset, inset + r + _run);
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(_CornerTickPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.radius != radius ||
      oldDelegate.rtl != rtl;
}

/// One outlined surface holding a group of related rows, divided by inset
/// hairlines.
///
/// Replaces "a stack of separate tiles": five tiles with five borders read as
/// five unrelated things, where one panel with four rules reads as one group
/// of five. Rows supply their own padding and tap handling.
class AppPanel extends StatelessWidget {
  final List<Widget> children;

  const AppPanel({super.key, required this.children});

  static const radius = BorderRadius.all(Radius.circular(24));

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.cardFill,
        borderRadius: radius,
        border: Border.all(color: AppColors.cardBorder),
      ),
      // Clips the rows' ink/press feedback to the panel's own corners.
      child: ClipRRect(
        borderRadius: radius,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          // Stretch, not the default centre: a Hairline has no intrinsic
          // width, so under loose constraints it lays out zero pixels wide
          // and the rules between rows silently vanish.
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Hairline(),
                ),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// The rounded-square badge an icon sits in at the start of a row.
class IconBadge extends StatelessWidget {
  final Widget child;
  final double size;

  const IconBadge({super.key, required this.child, this.size = 36});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      // Loosens the tight constraints a sized Container would otherwise pass
      // down, so an Image child keeps its own width/height — see
      // test/edit_badge_layout_test.dart.
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.barFill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: child,
    );
  }
}

/// The one outline every dialog is cut to: the 24 radius, ruled in the same
/// hairline as the panels and the nav bar.
///
/// Each screen used to declare its own copy of this shape, borderless — so a
/// dialog was a slightly lighter navy rectangle floating on a navy scrim,
/// with only its shadow to say where it ended.
const appDialogShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(24)),
  side: BorderSide(color: AppColors.hairline),
);

/// A dialog's title: centred, with a rule beneath it separating it from the
/// body.
///
/// Titles had drifted to three alignments (start, centre, hard right), two
/// colour tiers and two sizes across nine dialogs. This is the one form.
class AppDialogTitle extends StatelessWidget {
  final String text;

  const AppDialogTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'cairo',
            fontSize: 20,
            height: 1.4,
            fontWeight: FontWeight.w700,
            color: AppColors.heading,
          ),
        ),
        const SizedBox(height: 12),
        const Hairline(),
      ],
    );
  }
}

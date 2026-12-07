import 'package:flutter/material.dart';
import 'package:myadhan/theme/app_colors.dart';
import 'package:myadhan/view/AppOrnaments.dart';

/// The app's bottom sheet: a floating, outlined panel that rises from the
/// bottom edge, with a grab handle, a start-aligned header, and its actions
/// pinned at the foot.
///
/// A choice-from-a-list (an Adhan reciter, a calculation method) sits closer
/// to the thumb here than in a centred dialog, and the sheet can grow to fit
/// a long list without the dialog's cramped fixed-height scroll box.
///
/// [tall] sheets take most of the screen, for a list long enough to need a
/// search field; the rest size to their content and scroll past ~85%.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool tall = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: AppColors.scrim,
    elevation: 0,
    builder:
        (context) => Directionality(
          // Sheets sit above the screen's own Directionality(rtl).
          textDirection: TextDirection.rtl,
          child: Theme(
            // Same reason as the dialogs: the stock ripple is a harsh white
            // flash on this navy.
            data: Theme.of(context).copyWith(
              splashFactory: NoSplash.splashFactory,
              splashColor: Colors.transparent,
              highlightColor: Colors.transparent,
              hoverColor: Colors.transparent,
              focusColor: Colors.transparent,
            ),
            child: _AppSheetFrame(tall: tall, child: Builder(builder: builder)),
          ),
        ),
  );
}

class _AppSheetFrame extends StatelessWidget {
  final bool tall;
  final Widget child;

  const _AppSheetFrame({required this.tall, required this.child});

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final maxHeight = media.size.height * (tall ? 0.88 : 0.85);
    return Padding(
      // Lifted over the keyboard (the method search), and inset from the
      // screen's edges so the sheet reads as a panel, not a second screen.
      padding: EdgeInsets.fromLTRB(
        10,
        0,
        10,
        10 + media.viewInsets.bottom + media.padding.bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SizedBox(
          height: tall ? maxHeight : null,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppColors.sheetTop, AppColors.sheetBottom],
              ),
              borderRadius: BorderRadius.circular(36),
              border: Border.all(color: AppColors.hairline),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(36),
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 10),
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.outline,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Flexible(child: child),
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

/// A sheet's title, with an optional subtitle under it and an optional
/// control (a switch) at the far end.
class AppSheetHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const AppSheetHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(24, 18, 20, 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontFamily: 'cairo',
                      fontSize: 22,
                      height: 1.35,
                      fontWeight: FontWeight.w700,
                      color: AppColors.heading,
                    ),
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: const TextStyle(
                      fontFamily: 'cairo',
                      fontSize: 14,
                      height: 1.4,
                      color: AppColors.label,
                    ),
                  ),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ],
      ),
    );
  }
}

/// A section break inside a sheet: a label between two solid rules, each
/// capped with a small diamond at its outer end.
class AppSheetSectionHeading extends StatelessWidget {
  final String text;

  const AppSheetSectionHeading(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    Widget diamond() => Transform.rotate(
      angle: 0.785398, // 45°
      child: Container(width: 6, height: 6, color: AppColors.muted),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 4),
      child: Semantics(
        header: true,
        child: Row(
          children: [
            diamond(),
            const Expanded(child: Hairline(fade: HairlineFade.none)),
            const SizedBox(width: 14),
            Text(
              text,
              style: const TextStyle(
                fontFamily: 'cairo',
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.secondary,
              ),
            ),
            const SizedBox(width: 14),
            const Expanded(child: Hairline(fade: HairlineFade.none)),
            diamond(),
          ],
        ),
      ),
    );
  }
}

/// The radio mark: an outlined ring, with an accent dot when selected.
class AppRadioMark extends StatelessWidget {
  final bool selected;
  final bool enabled;

  const AppRadioMark({super.key, required this.selected, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    final ring =
        selected
            ? AppColors.accent
            : (enabled ? AppColors.faint : AppColors.inactive);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? AppColors.accentFillSoft : Colors.transparent,
        border: Border.all(color: ring, width: 2),
      ),
      alignment: Alignment.center,
      child: AnimatedScale(
        scale: selected ? 1 : 0,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutBack,
        child: Container(
          width: 12,
          height: 12,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.accent,
          ),
        ),
      ),
    );
  }
}

/// One choice in a sheet's list: radio mark, title, optional subtitle, and an
/// optional control at the far end (the preview button). Rows are divided by
/// an inset rule — pass [divider] false for the last one.
class AppSheetOption extends StatelessWidget {
  final bool selected;
  final String title;
  final String? subtitle;
  final TextDirection? subtitleDirection;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool divider;

  const AppSheetOption({
    super.key,
    required this.selected,
    required this.title,
    this.subtitle,
    this.subtitleDirection,
    this.trailing,
    this.onTap,
    this.divider = true,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      button: true,
      enabled: enabled,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        // Stretched, so the divider spans the row instead of collapsing to
        // zero width.
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onTap,
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                22,
                subtitle == null ? 14 : 11,
                trailing == null ? 22 : 10,
                subtitle == null ? 14 : 11,
              ),
              child: Row(
                children: [
                  AppRadioMark(selected: selected, enabled: enabled),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontFamily: 'cairo',
                            fontSize: 17,
                            height: 1.4,
                            fontWeight:
                                subtitle != null || selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                            color:
                                !enabled
                                    ? AppColors.label
                                    : selected
                                    ? AppColors.heading
                                    : AppColors.body,
                          ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            textDirection: subtitleDirection,
                            style: const TextStyle(
                              fontFamily: 'cairo',
                              fontSize: 13,
                              height: 1.3,
                              color: AppColors.label,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (trailing != null) trailing!,
                ],
              ),
            ),
          ),
          if (divider)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 22),
              child: Hairline(fade: HairlineFade.none),
            ),
        ],
      ),
    );
  }
}

enum _SheetButtonKind { primary, secondary, text }

/// A sheet's actions. One [primary] (filled, near-white — not the accent,
/// which means "selected"), an outlined [secondary], or a bare [text] one.
class AppSheetButton extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  final _SheetButtonKind _kind;

  const AppSheetButton.primary({
    super.key,
    required this.label,
    required this.onTap,
  }) : _kind = _SheetButtonKind.primary;

  const AppSheetButton.secondary({
    super.key,
    required this.label,
    required this.onTap,
  }) : _kind = _SheetButtonKind.secondary;

  const AppSheetButton.text({
    super.key,
    required this.label,
    required this.onTap,
  }) : _kind = _SheetButtonKind.text;

  @override
  State<AppSheetButton> createState() => _AppSheetButtonState();
}

class _AppSheetButtonState extends State<AppSheetButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final kind = widget._kind;
    final primary = kind == _SheetButtonKind.primary;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onTap();
        },
        child: AnimatedScale(
          scale: _pressed ? 0.97 : 1,
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: _pressed ? 0.82 : 1,
            duration: const Duration(milliseconds: 150),
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              alignment: Alignment.center,
              decoration: switch (kind) {
                _SheetButtonKind.primary => BoxDecoration(
                  color: AppColors.body,
                  borderRadius: BorderRadius.circular(12),
                ),
                _SheetButtonKind.secondary => BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.outline, width: 1.2),
                ),
                _SheetButtonKind.text => null,
              },
              // One line always: at a large text scale the label shrinks
              // rather than wrapping the button to two lines.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  widget.label,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'cairo',
                    fontSize: 16,
                    height: 1.3,
                    fontWeight:
                        kind == _SheetButtonKind.text
                            ? FontWeight.w600
                            : FontWeight.w700,
                    color: primary ? AppColors.surface : AppColors.body,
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

/// The foot of a sheet: its actions, pinned below the scrolling content.
class AppSheetActions extends StatelessWidget {
  final List<Widget> children;

  const AppSheetActions({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      child: Row(children: children),
    );
  }
}

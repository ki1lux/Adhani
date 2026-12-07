import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:myadhan/theme/app_colors.dart';

/// Adhani's shared canvas: the navy glow gradient plus the Islamic
/// geometric pattern overlay.
///
/// Consolidates the "flat `#0A2239` `Container` + full-bleed `Vector.svg`"
/// recipe that each screen used to re-implement itself. The glow (lighter
/// navy at the top easing into near-black at the bottom) gives the app depth
/// without any screen owning gradient math.
///
/// **To change the decoration, change it here** — this is the only place the
/// pattern is defined, so every screen follows automatically.
class AppBackground extends StatelessWidget {
  final Widget child;

  const AppBackground({super.key, required this.child});

  /// `Vector.svg` already bakes its own `<g opacity="0.51">` around every
  /// path and its own dark-navy fill — that's the exact recipe every screen
  /// used before this widget existed, and it read clearly against the navy
  /// background. Stacking an extra `Opacity`/`ColorFilter` on top of that
  /// (an earlier version of this file did) compounds the alpha down to a
  /// few percent and makes the tiling disappear — so don't add either here.

  @override
  Widget build(BuildContext context) {
    return Stack(
      // Expand, don't shrink-wrap. With the default loose fit the Stack
      // sizes itself to its non-positioned child — and on a screen whose
      // content ends in a SingleChildScrollView shorter than the viewport,
      // that collapsed the whole background to the content's height, leaving
      // bare Scaffold color below it.
      fit: StackFit.expand,
      children: [
        // Every layer below is static for the lifetime of the screen, but it
        // sits underneath content that animates — the compass dial at ~60Hz,
        // the clock's second hand, a scroll. The boundary keeps those frames
        // from re-recording this subtree. It does NOT keep it from being
        // drawn again: Impeller (Flutter's Android renderer) has no raster
        // cache, so every frame replays the layer's picture. That is why the
        // pattern is a bitmap (see [_PatternLayer]), not the SVG itself.
        const Positioned.fill(
          child: RepaintBoundary(
            child: IgnorePointer(child: AppBackgroundLayers()),
          ),
        ),
        child,
      ],
    );
  }
}

/// The decoration itself, without a child: the gradients and the pattern.
///
/// Split out so [AppBackground] can hand it to a `const` [RepaintBoundary]
/// subtree (a const widget is also skipped during rebuilds, not just
/// repaints), and so the bottom nav bar can paint the same backdrop inside
/// its capsule instead of blurring what is behind it (see `MainScreen`).
/// Lay it out at the full screen's size: the gradients and the pattern are
/// placed relative to the box it gets.
class AppBackgroundLayers extends StatelessWidget {
  const AppBackgroundLayers({super.key});

  // Top of the radial glow → mid navy (the base surface) → bottom fade.
  static const _glowTopSoft = Color(0xFF0F3348);
  static const _midNavy = Color(0xFF0A2740);
  static const _bottomFade = Color(0xFF061726);
  static const _bottomDeep = Color(0xFF05131F);

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Base vertical fade: glow at the top, deep navy at the bottom.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [_glowTopSoft, _midNavy, _bottomFade, _bottomDeep],
              stops: [0.0, 0.38, 0.82, 1.0],
            ),
          ),
        ),
        // Radial hotspot near the top so the glow reads as light falling
        // from above rather than a flat linear ramp.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0.0, -0.85),
              radius: 0.65,
              // Kept in lockstep with _glowTopSoft (same base hue, same
              // darkening) rather than tuned per-screen — screens without
              // a light card covering the very top (PrayerTimeScreen,
              // Qibla) expose this hotspot directly, so darkening the one
              // shared color keeps every screen consistent instead of
              // forking the background per-screen.
              colors: [Color(0xB30F3348), Color(0x000F3348)],
              stops: [0.0, 1.0],
            ),
          ),
        ),
        // A single soft band of light crossing the page on the diagonal, so
        // the surface reads as lit from one side rather than as a flat ramp.
        // The accent hue at 7% — far below anything that could be mistaken
        // for the accent's "active" meaning — and static, like every other
        // layer here, so it costs one raster of the retained layer and
        // nothing per frame.
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: const Alignment(-1.0, -0.55),
              end: const Alignment(1.0, 0.35),
              colors: [
                AppColors.sheen.withValues(alpha: 0),
                AppColors.sheen,
                AppColors.sheen.withValues(alpha: 0),
              ],
              stops: const [0.18, 0.5, 0.82],
            ),
          ),
        ),
        // Islamic geometric pattern overlay (assets/Vector.svg — a girih-style
        // tiling). Drawn as-is, same as every screen did before this widget
        // existed — its own dark-navy fill and baked-in group opacity are
        // already tuned to read against this background.
        const _PatternLayer(),
      ],
    );
  }
}

/// `assets/Vector.svg`, placed exactly as `SvgPicture.asset(fit:
/// BoxFit.cover, alignment: Alignment.topCenter)` placed it, but painted from
/// a bitmap.
///
/// The SVG is ~300 paths and 350 KB of path data under a group opacity.
/// Drawn as vectors, Impeller re-tessellates all of it and opens an offscreen
/// layer for the opacity on every frame of every screen. Measured on the
/// Android 16 emulator, that held the app to 13–21 fps with ~98% of frames
/// late, even sitting idle. Rasterized once, a frame costs one textured quad.
///
/// The bitmap is made at the box's size in physical pixels, so it maps 1:1
/// to the screen. Until it's ready (the first few frames after launch) the
/// pattern is simply absent; at its ~1% alpha the arrival isn't visible.
class _PatternLayer extends StatelessWidget {
  const _PatternLayer();

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        if (!size.isFinite || size.isEmpty) return const SizedBox.shrink();
        return _PatternImage(size: size, devicePixelRatio: dpr);
      },
    );
  }
}

class _PatternImage extends StatefulWidget {
  final Size size;
  final double devicePixelRatio;

  const _PatternImage({required this.size, required this.devicePixelRatio});

  @override
  State<_PatternImage> createState() => _PatternImageState();
}

class _PatternImageState extends State<_PatternImage> {
  ui.Image? _image;
  Object? _requested;

  @override
  void initState() {
    super.initState();
    _request();
  }

  @override
  void didUpdateWidget(_PatternImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.size != widget.size ||
        oldWidget.devicePixelRatio != widget.devicePixelRatio) {
      _request();
    }
  }

  void _request() {
    final key = PatternRaster.keyFor(widget.size, widget.devicePixelRatio);
    _requested = key;
    // Synchronously available when another screen already made it, so a
    // tab opened later shows the pattern in its very first frame.
    final ready = PatternRaster.cached(key);
    if (ready != null) {
      _image = ready;
      return;
    }
    PatternRaster.imageFor(widget.size, widget.devicePixelRatio).then(
      (image) {
        if (!mounted || _requested != key) return;
        setState(() => _image = image);
      },
      onError: (Object _) {
        // No pattern beats a broken screen; the gradients still draw.
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return const SizedBox.shrink();
    return CustomPaint(size: widget.size, painter: _ImagePainter(image));
  }
}

class _ImagePainter extends CustomPainter {
  final ui.Image image;

  const _ImagePainter(this.image);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.low,
    );
  }

  @override
  bool shouldRepaint(_ImagePainter oldDelegate) => oldDelegate.image != image;
}

/// Makes and keeps the pattern bitmaps, one per physical size.
///
/// Every screen fills the same space, so in practice there is one entry; a
/// second appears only for a box of another size (the keyboard shrinking a
/// screen). Old entries are dropped, not disposed: a screen may still be
/// painting one, and an undisposed `ui.Image` is freed when unreachable.
@visibleForTesting
class PatternRaster {
  PatternRaster._();

  static const _asset = 'assets/Vector.svg';
  static const _maxEntries = 3;

  static Future<PictureInfo>? _picture;
  static final _pending = <String, Future<ui.Image>>{};
  static final _done = <String, ui.Image>{}; // insertion-ordered

  static String keyFor(Size size, double devicePixelRatio) =>
      '${(size.width * devicePixelRatio).round()}x'
      '${(size.height * devicePixelRatio).round()}';

  static ui.Image? cached(String key) => _done[key];

  static Future<ui.Image> imageFor(Size size, double devicePixelRatio) {
    final key = keyFor(size, devicePixelRatio);
    final done = _done[key];
    if (done != null) return Future.value(done);
    return _pending.putIfAbsent(key, () async {
      try {
        final info =
            await (_picture ??= vg.loadPicture(
              const SvgAssetLoader(_asset),
              null,
            ));
        final image = await render(info, size, devicePixelRatio);
        _done[key] = image;
        while (_done.length > _maxEntries) {
          _done.remove(_done.keys.first);
        }
        return image;
      } finally {
        _pending.remove(key);
      }
    });
  }

  /// Draws [info] into a [size] box the way `SvgPicture` with
  /// `BoxFit.cover` and `Alignment.topCenter` does: scaled to cover, centred
  /// across, pinned to the top, clipped to the box.
  @visibleForTesting
  static Future<ui.Image> render(
    PictureInfo info,
    Size size,
    double devicePixelRatio,
  ) {
    final width = math.max(1, (size.width * devicePixelRatio).round());
    final height = math.max(1, (size.height * devicePixelRatio).round());
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(width / size.width, height / size.height);
    canvas.clipRect(Offset.zero & size);
    final source = info.size;
    final fitted = applyBoxFit(BoxFit.cover, source, size);
    final scale = fitted.destination.width / fitted.source.width;
    final target = Alignment.topCenter.inscribe(
      Size(source.width * scale, source.height * scale),
      Offset.zero & size,
    );
    canvas.translate(target.left, target.top);
    canvas.scale(scale);
    canvas.drawPicture(info.picture);
    final picture = recorder.endRecording();
    return picture.toImage(width, height).whenComplete(picture.dispose);
  }
}

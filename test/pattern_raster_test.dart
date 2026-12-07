import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myadhan/view/AppBackground.dart';

/// `AppBackground` paints `assets/Vector.svg` from a bitmap (for speed: see
/// `_PatternLayer`). The bitmap has to be what `SvgPicture.asset(fit:
/// BoxFit.cover, alignment: Alignment.topCenter)` drew before, or the
/// identity's pattern would shift or rescale. These compare the two, pixel
/// by pixel, in boxes that cover by width, by height, and phone-shaped.
void main() {
  const asset = 'assets/Vector.svg';

  Future<Uint8List> svgPicturePixels(WidgetTester tester, Size size) async {
    final key = GlobalKey();
    await tester.binding.setSurfaceSize(size);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox.fromSize(
              size: size,
              child: SvgPicture.asset(
                asset,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
              ),
            ),
          ),
        ),
      ),
    );
    // SvgPicture decodes off the frame; let it land.
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData();
      image.dispose();
      return data!.buffer.asUint8List();
    });
    return bytes!;
  }

  Future<Uint8List> rasterPixels(WidgetTester tester, Size size) async {
    final bytes = await tester.runAsync(() async {
      final info = await vg.loadPicture(const SvgAssetLoader(asset), null);
      final ui.Image image = await PatternRaster.render(info, size, 1.0);
      final data = await image.toByteData();
      image.dispose();
      info.picture.dispose();
      return data!.buffer.asUint8List();
    });
    return bytes!;
  }

  for (final size in const [
    Size(411, 914), // a phone's body: covers by width
    Size(200, 914), // tall and narrow: covers by height, crops the sides
    Size(600, 500), // wide: covers by width, crops the bottom
  ]) {
    testWidgets('the pattern bitmap matches SvgPicture in a $size box', (
      tester,
    ) async {
      final expected = await svgPicturePixels(tester, size);
      final actual = await rasterPixels(tester, size);
      expect(actual.length, expected.length);

      var painted = 0;
      var different = 0;
      for (var i = 0; i < expected.length; i += 4) {
        if (expected[i + 3] != 0) painted++;
        for (var c = 0; c < 4; c++) {
          if ((expected[i + c] - actual[i + c]).abs() > 1) {
            different++;
            break;
          }
        }
      }
      final pixels = expected.length ~/ 4;
      // The pattern must really be there, or the comparison proves nothing.
      expect(painted, greaterThan(pixels ~/ 50), reason: 'pattern drawn');
      // Anti-aliasing may round a stray edge pixel differently; a shifted or
      // rescaled pattern would differ on a large share of them.
      expect(
        different,
        lessThan(pixels ~/ 500),
        reason: '$different of $pixels pixels differ',
      );
    });
  }
}

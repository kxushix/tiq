// Renders the native splash images from the same TiqLogo painter that the
// Flutter splash draws, so the native splash and Flutter's first frame are
// pixel-identical: one screen, not two.
//
// Run after any change to the logo, then regenerate the native files:
//   fvm flutter test tool/render_splash_images_test.dart
//   fvm dart run flutter_native_splash:create
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tiq/brand/tiq_brand.dart';
import 'package:tiq/screens/splash_screen.dart';

/// flutter_native_splash treats source images as 4x (xxxhdpi).
const _density = 4.0;

/// Android 12+ shows the splash icon on a 288 dp canvas (no icon
/// background) and crops it to a 192 dp circle.
const _android12Canvas = 288.0;

void main() {
  const logo = SplashScreen.logoWidth;
  final logoHeight = (logo / TiqLogo.aspectRatio).ceilToDouble();

  testWidgets('render splash-logo.png (iOS, Android < 12)', (tester) async {
    await _render(
      tester,
      Size(logo, logoHeight),
      'assets/logo/splash-logo.png',
    );
  });

  testWidgets('render splash-android12.png', (tester) async {
    // The logo's far corners must stay inside the 192 dp crop circle.
    final halfDiagonal = const Offset(
      logo / 2,
      logo / TiqLogo.aspectRatio / 2,
    ).distance;
    expect(
      halfDiagonal,
      lessThan(96),
      reason: 'logo would be cropped on Android 12+',
    );
    await _render(
      tester,
      const Size.square(_android12Canvas),
      'assets/logo/splash-android12.png',
    );
  });
}

Future<void> _render(WidgetTester tester, Size canvas, String path) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: key,
          child: SizedBox.fromSize(
            size: canvas,
            child: const Center(child: TiqLogo(width: SplashScreen.logoWidth)),
          ),
        ),
      ),
    ),
  );
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: _density);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File(path).writeAsBytes(bytes!.buffer.asUint8List());
    // ignore: avoid_print
    print('$path: ${image.width}×${image.height} px');
  });
}

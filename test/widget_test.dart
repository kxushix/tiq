import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tiq/brand/tiq_brand.dart';
import 'package:tiq/main.dart';
import 'package:tiq/screens/home_screen.dart';

void main() {
  testWidgets('splash shows tagline, then opens home', (tester) async {
    await tester.pumpWidget(const TiqApp());
    expect(find.byType(TiqLogo), findsOneWidget);

    // Tagline starts hidden, then animates in.
    Opacity wordOpacity() => tester.widget<Opacity>(find
        .ancestor(of: find.text('Think'), matching: find.byType(Opacity))
        .first);
    expect(wordOpacity().opacity, 0);
    await tester.pump(const Duration(milliseconds: 300)); // start delay
    await tester.pump(const Duration(milliseconds: 1400));
    expect(wordOpacity().opacity, 1);

    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.bySemanticsLabel(TiqBrand.tagline), findsOneWidget);
  });

  testWidgets('logo golden', (tester) async {
    await tester.pumpWidget(const Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          child: ColoredBox(color: TiqColors.ink, child: TiqLogo(width: 572)),
        ),
      ),
    ));
    await expectLater(
        find.byType(RepaintBoundary).first, matchesGoldenFile('goldens/logo.png'));
  });
}

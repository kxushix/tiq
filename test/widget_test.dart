import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tiq/brand/tiq_brand.dart';
import 'package:tiq/brand/tiq_theme.dart';
import 'package:tiq/core/db/tiq_database.dart';
import 'package:tiq/core/speech/speech_service.dart';
import 'package:tiq/main.dart';
import 'package:tiq/screens/home_screen.dart';

import 'support/fake_speech_service.dart';

/// A fresh database per test; the app closes it when the test ends.
TiqDatabase _memoryDb() => TiqDatabase(NativeDatabase.memory());

/// Removes the app before the test ends. Drift cleans up a closed live
/// query on a zero-length timer, which must run inside the test.
Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  // The timer is made after the async close of the queue, so run time
  // forward a little, twice.
  await tester.pump(const Duration(milliseconds: 1));
  await tester.pump(const Duration(milliseconds: 1));
}

Future<void> _pastSplash(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('splash shows tagline, then opens home', (tester) async {
    await tester.pumpWidget(
      TiqApp(speechService: FakeSpeechService(), database: _memoryDb()),
    );
    expect(find.byType(TiqLogo), findsOneWidget);

    // Tagline starts hidden, then animates in.
    Opacity wordOpacity() => tester.widget<Opacity>(
      find
          .ancestor(of: find.text('Think'), matching: find.byType(Opacity))
          .first,
    );
    expect(wordOpacity().opacity, 0);
    await tester.pump(const Duration(milliseconds: 300)); // start delay
    await tester.pump(const Duration(milliseconds: 1400));
    expect(wordOpacity().opacity, 1);

    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.bySemanticsLabel(TiqBrand.tagline), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('tap mic, speak, edit and save into the queue', (tester) async {
    final speech = FakeSpeechService();
    await tester.pumpWidget(
      TiqApp(speechService: speech, database: _memoryDb()),
    );
    await _pastSplash(tester);
    expect(find.text('Your queue is empty.'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Start listening'));
    // The mic pulse repeats while recording, so pump fixed time steps.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(speech.calls, contains('start'));

    speech.emit(SpeechStarted(onDevice: true));
    speech.emit(SpeechPartial(text: 'remind me to call rahul'));
    await tester.pump();
    expect(find.text('remind me to call rahul'), findsOneWidget);
    expect(find.text('On device'), findsOneWidget);

    speech.emit(SpeechFinal(text: 'remind me to call rahul tomorrow at 10'));
    speech.emit(SpeechEnded());
    await tester.pumpAndSettle();
    expect(
      find.text('Remind me to call rahul tomorrow at 10.'),
      findsOneWidget,
    );

    // The understanding shows under the text and follows edits.
    expect(find.text('TIQ UNDERSTOOD'), findsOneWidget);
    expect(find.textContaining('Reminder · Call rahul ·'), findsOneWidget);

    await tester.enterText(
      find.byType(TextField),
      'Remind me to call Rahul tomorrow at 10 AM.',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(
      find.text('Remind me to call Rahul tomorrow at 10 AM.'),
      findsOneWidget,
    );
    expect(find.text('Your queue is empty.'), findsNothing);
    // Stored in the database, and shown with what tiQ understood.
    expect(find.textContaining('Reminder · Call Rahul ·'), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('permanently denied permission offers Settings', (tester) async {
    final speech = FakeSpeechService(
      permission: SpeechPermission.permanentlyDenied,
    );
    await tester.pumpWidget(
      TiqApp(speechService: speech, database: _memoryDb()),
    );
    await _pastSplash(tester);

    await tester.tap(find.bySemanticsLabel('Start listening'));
    await tester.pumpAndSettle();
    expect(find.text('Microphone access needed'), findsOneWidget);

    await tester.tap(find.text('Open Settings'));
    expect(speech.calls, contains('openAppSettings'));
    expect(speech.calls, isNot(contains('start')));
    await _unmount(tester);
  });

  testWidgets('logo golden', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            child: ColoredBox(color: TiqColors.ink, child: TiqLogo(width: 572)),
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(RepaintBoundary).first,
      matchesGoldenFile('goldens/logo.png'),
    );
  });
}

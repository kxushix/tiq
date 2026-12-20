import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'brand/tiq_brand.dart';
import 'brand/tiq_theme.dart';
import 'core/db/capture_repository.dart';
import 'core/db/tiq_database.dart';
import 'core/logging/log.dart';
import 'core/logging/tiq_bloc_observer.dart';
import 'core/speech/speech_service.dart';
import 'screens/splash_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  _setUpLogging();
  Log.i(
    'App',
    'Starting tiQ (${kReleaseMode
        ? 'release'
        : kProfileMode
        ? 'profile'
        : 'debug'})',
  );
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: TiqColors.ink,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const TiqApp());
}

/// Every error ends up in the log, with its stack.
void _setUpLogging() {
  Bloc.observer = const TiqBlocObserver();
  FlutterError.onError = (details) {
    Log.e('Flutter', details.exceptionAsString(), null, details.stack);
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    Log.e('Async', 'Uncaught error', error, stack);
    return true;
  };
}

class TiqApp extends StatelessWidget {
  const TiqApp({super.key, this.speechService, this.database});

  /// Overrides the native recogniser (used by tests).
  final SpeechService? speechService;

  /// Overrides the on-device database (tests use one in memory).
  final TiqDatabase? database;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<SpeechService>(
          create: (_) => speechService ?? NativeSpeechService(),
        ),
        RepositoryProvider<TiqDatabase>(
          create: (_) => database ?? TiqDatabase.onDevice(),
          // Close only the database this app opened; a test closes its own.
          dispose: database == null ? (db) => unawaited(db.close()) : null,
        ),
        RepositoryProvider<CaptureRepository>(
          create: (context) => CaptureRepository(context.read<TiqDatabase>()),
        ),
      ],
      child: MaterialApp(
        title: TiqBrand.name,
        debugShowCheckedModeBanner: false,
        theme: TiqTheme.dark,
        home: const SplashScreen(),
      ),
    );
  }
}

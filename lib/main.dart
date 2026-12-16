import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'brand/tiq_brand.dart';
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
  const TiqApp({super.key, this.speechService});

  /// Overrides the native recogniser (used by tests).
  final SpeechService? speechService;

  @override
  Widget build(BuildContext context) {
    return RepositoryProvider<SpeechService>(
      create: (_) => speechService ?? NativeSpeechService(),
      child: MaterialApp(
        title: TiqBrand.name,
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: TiqColors.ink,
          colorScheme: const ColorScheme.dark(
            primary: TiqColors.red,
            surface: TiqColors.ink,
            onSurface: TiqColors.paper,
          ),
        ),
        home: const SplashScreen(),
      ),
    );
  }
}

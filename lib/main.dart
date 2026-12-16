import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'brand/tiq_brand.dart';
import 'screens/splash_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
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

class TiqApp extends StatelessWidget {
  const TiqApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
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
    );
  }
}

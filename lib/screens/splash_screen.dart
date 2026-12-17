import 'package:material_ui/material_ui.dart';

import '../brand/tiq_brand.dart';
import 'home_screen.dart';
import '../core/logging/log.dart';

/// Picks up where the native splash ends: the logo sits in the same place
/// and size, the red dot pulses, then the tagline rises in word by word
/// ("Think" "It" · "Queue" "It"), each red period pops in, and the logo
/// flies into the home screen header.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  /// Logo width in dp. The native splash images are rendered from this
  /// (tool/render_splash_images_test.dart), so both splashes match exactly.
  static const logoWidth = 168.0;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const _total = Duration(milliseconds: 3200);

  /// Wait a moment after the first frame, so start-up work does not eat
  /// the first frames of the animation (that made the text "just appear").
  static const _startDelay = Duration(milliseconds: 250);

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: _total,
  );

  Animation<double> _at(
    double begin,
    double end, [
    Curve curve = Curves.linear,
  ]) => CurvedAnimation(
    parent: _c,
    curve: Interval(begin, end, curve: curve),
  );

  // Timeline (fractions of _total).
  late final _dot = _at(0.00, 0.22);
  late final _think = _at(0.18, 0.36, Curves.easeOutCubic);
  late final _it1 = _at(0.25, 0.43, Curves.easeOutCubic);
  late final _dot1 = _at(0.38, 0.52, Curves.elasticOut);
  late final _queue = _at(0.40, 0.58, Curves.easeOutCubic);
  late final _it2 = _at(0.47, 0.65, Curves.easeOutCubic);
  late final _dot2 = _at(0.60, 0.74, Curves.elasticOut);
  // 0.74 → 1.0: hold, so the tagline can be read.

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (MediaQuery.of(context).disableAnimations) {
        _c.value = 1;
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        _goHome();
        return;
      }
      await Future<void>.delayed(_startDelay);
      if (!mounted) return;
      await _c.forward();
      _goHome();
    });
  }

  // The dot "breathes": shrinks away, then springs back in.
  double get _dotValue {
    final v = _dot.value;
    if (v == 0) return 1;
    return v < 0.25 ? 1 - v * 4 : (v - 0.25) / 0.75;
  }

  void _goHome() {
    if (!mounted) return;
    Log.i('Splash', 'Done, opening home');
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 700),
        pageBuilder: (_, _, _) => const HomeScreen(),
        transitionsBuilder: (_, a, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TiqColors.ink,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Same centre and width as the native splash image.
          Center(
            child: Hero(
              tag: 'tiq-logo',
              child: AnimatedBuilder(
                animation: _dot,
                builder: (_, _) =>
                    TiqLogo(width: SplashScreen.logoWidth, dot: _dotValue),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: MediaQuery.sizeOf(context).height / 2 + 72,
            child: Semantics(
              label: TiqBrand.tagline,
              excludeSemantics: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  _RisingWord('Think', _think),
                  const SizedBox(width: 5),
                  _RisingWord('It', _it1),
                  _Period(_dot1),
                  const SizedBox(width: 12),
                  _RisingWord('Queue', _queue),
                  const SizedBox(width: 5),
                  _RisingWord('It', _it2),
                  _Period(_dot2),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const _taglineStyle = TextStyle(
  color: TiqColors.paper,
  fontSize: 17,
  fontWeight: FontWeight.w500,
  letterSpacing: 0.4,
);

/// A word that rises up from behind an invisible line (masked reveal).
class _RisingWord extends StatelessWidget {
  const _RisingWord(this.text, this.animation);

  final String text;
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: AnimatedBuilder(
        animation: animation,
        builder: (_, child) => Opacity(
          opacity: animation.value.clamp(0.0, 1.0),
          child: FractionalTranslation(
            translation: Offset(0, 1 - animation.value),
            child: child,
          ),
        ),
        child: Text(text, style: _taglineStyle),
      ),
    );
  }
}

/// The red period: pops in with a small spring.
class _Period extends StatelessWidget {
  const _Period(this.animation);

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: animation,
      alignment: const Alignment(0, 0.6),
      child: const Text(
        '.',
        style: TextStyle(
          color: TiqColors.red,
          fontSize: 17,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

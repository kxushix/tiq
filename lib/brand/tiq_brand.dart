import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Brand colours for tiQ.
abstract final class TiqColors {
  static const ink = Color(0xFF0B0B0C);
  static const paper = Color(0xFFFFFFFF);
  static const red = Color(0xFFE5202E);
  static const muted = Color(0xFF8A8A8F);
  static const surface = Color(0xFF161618);
}

abstract final class TiqBrand {
  static const name = 'tiQ';
  static const tagline = 'Think It. Queue It.';
}

/// The tiQ wordmark, drawn as vector strokes (same geometry as
/// assets/logo/*.svg), so it stays sharp at every size.
///
/// [draw] (0–1) animates the letter strokes on; [dot] (0–1) drops in the
/// red dot. Both default to 1 (the finished logo).
class TiqLogo extends StatelessWidget {
  const TiqLogo({
    super.key,
    this.width = 168,
    this.color = TiqColors.paper,
    this.draw = 1,
    this.dot = 1,
  });

  final double width;
  final Color color;
  final double draw;
  final double dot;

  /// Width / height of the logo's drawn bounds.
  static const aspectRatio = _LogoPainter.boundsW / _LogoPainter.boundsH;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: TiqBrand.name,
      image: true,
      child: CustomPaint(
        size: Size(width, width / aspectRatio),
        painter: _LogoPainter(color: color, draw: draw, dot: dot),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter({required this.color, required this.draw, required this.dot});

  final Color color;
  final double draw;
  final double dot;

  // Drawn bounds in logo units (stroke caps included).
  static const boundsX = -4.0, boundsY = 39.0;
  static const boundsW = 572.0, boundsH = 289.0;
  static const stroke = 44.0;

  // Each stroke with its [start, end] window on the draw timeline.
  static final List<(Path, double, double)> _strokes = [
    (
      Path()
        ..moveTo(60, 62)
        ..lineTo(60, 226)
        ..arcToPoint(
          const Offset(112, 278),
          radius: const Radius.circular(52),
          clockwise: false,
        )
        ..lineTo(132, 278),
      0.00,
      0.40,
    ),
    (
      Path()
        ..moveTo(18, 142)
        ..lineTo(128, 142),
      0.20,
      0.45,
    ),
    (
      Path()
        ..moveTo(210, 142)
        ..lineTo(210, 278),
      0.30,
      0.55,
    ),
    (
      Path()..addArc(
        Rect.fromCircle(center: const Offset(410, 170), radius: 108),
        -math.pi / 2,
        math.pi * 1.999,
      ),
      0.40,
      0.90,
    ),
    (
      Path()
        ..moveTo(487, 247)
        ..lineTo(546, 306),
      0.82,
      1.00,
    ),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / boundsW;
    canvas
      ..save()
      ..scale(scale)
      ..translate(-boundsX, -boundsY);

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    for (final (path, start, end) in _strokes) {
      final t = ((draw - start) / (end - start)).clamp(0.0, 1.0);
      if (t <= 0) continue;
      final eased = Curves.easeInOutCubic.transform(t);
      canvas.drawPath(eased >= 1 ? path : _partial(path, eased), paint);
    }

    if (dot > 0) {
      final s = Curves.elasticOut.transform(dot.clamp(0.0, 1.0));
      final drop = (1 - Curves.easeOutCubic.transform(dot)) * -40;
      canvas.drawCircle(
        Offset(210, 66 + drop),
        27 * s,
        Paint()
          ..color = TiqColors.red
          ..isAntiAlias = true,
      );
    }
    canvas.restore();
  }

  static Path _partial(Path path, double t) {
    final out = Path();
    for (final m in path.computeMetrics()) {
      out.addPath(m.extractPath(0, m.length * t), Offset.zero);
    }
    return out;
  }

  @override
  bool shouldRepaint(_LogoPainter old) =>
      old.draw != draw || old.dot != dot || old.color != color;
}

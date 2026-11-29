import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';

/// Persistent 120fps orange wave background driven directly via CustomPainter.repaint
/// (zero widget rebuilds, zero stencil clipPath, cached gradient shader).
/// - [morphAnimation] = 0.0 -> Welcome 3-bump cloud wave
/// - [morphAnimation] = 1.0 -> Sign-Up sleek asymmetric sweeping S-wave
class AuthWaveBackground extends StatefulWidget {
  const AuthWaveBackground({
    super.key,
    required this.breatheAnimation,
    required this.morphAnimation,
  });

  final Animation<double> breatheAnimation;
  final Animation<double> morphAnimation;

  @override
  State<AuthWaveBackground> createState() => _AuthWaveBackgroundState();
}

class _AuthWaveBackgroundState extends State<AuthWaveBackground> {
  late Listenable _repaint;
  late _MorphingOrangeWavePainter _painter;

  @override
  void initState() {
    super.initState();
    _initPainter();
  }

  @override
  void didUpdateWidget(covariant AuthWaveBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.breatheAnimation != widget.breatheAnimation ||
        oldWidget.morphAnimation != widget.morphAnimation) {
      _initPainter();
    }
  }

  void _initPainter() {
    _repaint = Listenable.merge([
      widget.breatheAnimation,
      widget.morphAnimation,
    ]);
    _painter = _MorphingOrangeWavePainter(
      breatheAnimation: widget.breatheAnimation,
      morphAnimation: widget.morphAnimation,
      repaint: _repaint,
    );
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        isComplex: true,
        willChange: true,
        painter: _painter,
      ),
    );
  }
}

class _MorphingOrangeWavePainter extends CustomPainter {
  _MorphingOrangeWavePainter({
    required this.breatheAnimation,
    required this.morphAnimation,
    required super.repaint,
  });

  final Animation<double> breatheAnimation;
  final Animation<double> morphAnimation;

  Size? _cachedSize;
  Paint? _cachedFillPaint;

  final Paint _rimPaint = Paint()
    ..color = Colors.white.withValues(alpha: 0.30)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4;

  final Paint _bubblePaint = Paint()
    ..color = Colors.white.withValues(alpha: 0.09)
    ..style = PaintingStyle.fill;

  final Paint _ribbonWhitePaint = Paint()
    ..color = Colors.white.withValues(alpha: 0.28)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.4;

  final Paint _ribbonGoldPaint = Paint()
    ..color = const Color(0xFFFFD180).withValues(alpha: 0.32)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.0;

  final Paint _orbPaint = Paint()
    ..color = const Color(0xFFFFC166).withValues(alpha: 0.33)
    ..style = PaintingStyle.fill;

  Paint _getFillPaint(Size size) {
    if (_cachedSize != size || _cachedFillPaint == null) {
      _cachedSize = size;
      _cachedFillPaint = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary,
            Color(0xFFFF6A00),
            Color(0xFFE85200),
          ],
          stops: [0.0, 0.68, 1.0],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
        ..style = PaintingStyle.fill;
    }
    return _cachedFillPaint!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final phase = breatheAnimation.value * 2 * math.pi;
    final t = morphAnimation.value.clamp(0.0, 1.0);

    final sinP = math.sin(phase);
    final cosP = math.cos(phase);
    final breatheMain = sinP * 7.0;
    final breatheSide = cosP * 5.5;
    final breatheRim = math.sin(phase - 0.8) * 6.0;

    // Cheap rectangular clip instead of expensive per-frame cubic stencil clipPath
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    // 3 connected cubic segments -> exact 1-to-1 morph:
    // t = 0.0: Welcome 3-bump cloud
    // t = 1.0: Sign-Up sleek high-left sweeping S-wave
    final startY = lerpDouble(
      86 + breatheSide * 0.4,
      36 + breatheSide * 0.35,
      t,
    )!;

    final c1x = lerpDouble(w * 0.08, w * 0.14, t)!;
    final c1y = lerpDouble(32 + breatheSide, 14 + breatheMain * 0.6, t)!;
    final c2x = lerpDouble(w * 0.18, w * 0.26, t)!;
    final c2y = lerpDouble(26 + breatheSide * 0.5, 18 + breatheSide * 0.4, t)!;
    final p1x = lerpDouble(w * 0.28, w * 0.38, t)!;
    final p1y = lerpDouble(42 - breatheSide * 0.3, 44 - breatheSide * 0.2, t)!;

    final c3x = lerpDouble(w * 0.40, w * 0.52, t)!;
    final c3y = lerpDouble(2 + breatheMain, 74 - breatheMain * 0.5, t)!;
    final c4x = lerpDouble(w * 0.60, w * 0.64, t)!;
    final c4y = lerpDouble(2 + breatheMain, 80 + breatheSide * 0.5, t)!;
    final p2x = lerpDouble(w * 0.72, w * 0.76, t)!;
    final p2y = lerpDouble(42 + breatheSide * 0.3, 62 + breatheSide * 0.3, t)!;

    final c5x = lerpDouble(w * 0.82, w * 0.86, t)!;
    final c5y = lerpDouble(26 - breatheSide * 0.5, 48 - breatheSide * 0.4, t)!;
    final c6x = lerpDouble(w * 0.92, w * 0.94, t)!;
    final c6y = lerpDouble(32 - breatheSide, 46 - breatheMain * 0.4, t)!;
    final endY = lerpDouble(
      86 - breatheSide * 0.4,
      58 - breatheSide * 0.3,
      t,
    )!;

    final backPath = Path()
      ..moveTo(0, startY)
      ..cubicTo(c1x, c1y, c2x, c2y, p1x, p1y)
      ..cubicTo(c3x, c3y, c4x, c4y, p2x, p2y)
      ..cubicTo(c5x, c5y, c6x, c6y, w, endY)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(backPath, _getFillPaint(size));

    // Parallel scalloped rim line morphing smoothly alongside the top wave
    final rimOffset = lerpDouble(40, 34, t)!;
    final frontArc = Path()
      ..moveTo(-10, startY + rimOffset + breatheRim * 0.3)
      ..cubicTo(
        c1x,
        c1y + rimOffset + breatheRim * 0.4,
        c2x,
        c2y + rimOffset,
        p1x,
        p1y + rimOffset - breatheRim * 0.2,
      )
      ..cubicTo(
        c3x,
        c3y + rimOffset - breatheRim * 0.6,
        c4x,
        c4y + rimOffset - breatheRim * 0.4,
        p2x,
        p2y + rimOffset + breatheRim * 0.2,
      )
      ..cubicTo(
        c5x,
        c5y + rimOffset,
        c6x,
        c6y + rimOffset + breatheRim * 0.4,
        w + 10,
        endY + rimOffset - breatheRim * 0.3,
      );
    canvas.drawPath(frontArc, _rimPaint);

    // Subtle floating ambient bubbles
    canvas.drawCircle(
      Offset(w * 0.16, h * 0.24 + sinP * 5),
      26 + sinP * 4.5,
      _bubblePaint,
    );
    canvas.drawCircle(
      Offset(w * 0.86, h * 0.28 + cosP * 6),
      34 + cosP * 5.5,
      _bubblePaint,
    );

    // Luminous bottom ribbons & warm orb glide smoothly between Welcome (0.90)
    // and Sign-Up (0.76) so they always sit right behind the active GlassButton
    final ribbonBase = lerpDouble(0.90, 0.76, t)!;
    final orbX = lerpDouble(
      w * 0.74 + sinP * 14,
      w * 0.50 + sinP * 28,
      t,
    )!;

    final ribbonPath1 = Path()
      ..moveTo(-20, h * ribbonBase + sinP * 6)
      ..quadraticBezierTo(
        w * 0.35,
        h * (ribbonBase - 0.08) - cosP * 8,
        w * 0.72,
        h * (ribbonBase + 0.01) + sinP * 6,
      )
      ..quadraticBezierTo(
        w * 0.88,
        h * (ribbonBase + 0.05),
        w + 20,
        h * (ribbonBase - 0.06) - sinP * 5,
      );
    canvas.drawPath(ribbonPath1, _ribbonWhitePaint);

    final ribbonPath2 = Path()
      ..moveTo(-20, h * (ribbonBase + 0.06) - cosP * 5)
      ..quadraticBezierTo(
        w * 0.45,
        h * (ribbonBase - 0.03) + sinP * 7,
        w + 20,
        h * (ribbonBase + 0.02) - cosP * 6,
      );
    canvas.drawPath(ribbonPath2, _ribbonGoldPaint);

    canvas.drawCircle(
      Offset(orbX, h * ribbonBase + cosP * 6),
      lerpDouble(40, 44, t)!,
      _orbPaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MorphingOrangeWavePainter oldDelegate) => false;
}
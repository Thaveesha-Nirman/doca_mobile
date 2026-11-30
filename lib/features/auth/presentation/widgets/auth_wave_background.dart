import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';

/// Paints the animated orange wave shared by the authentication screens.
/// The painter listens to animation ticks directly so the widget can stay built.
/// - [morphAnimation] = -1.0 -> Log-In rising right-crest wave
/// - [morphAnimation] =  0.0 -> Welcome 3-bump cloud wave
/// - [morphAnimation] = +1.0 -> Sign-Up high-left sweeping S-wave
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
    // Reconnect the painter when either animation instance changes.
    if (oldWidget.breatheAnimation != widget.breatheAnimation ||
        oldWidget.morphAnimation != widget.morphAnimation) {
      _initPainter();
    }
  }

  void _initPainter() {
    // Either a breathing tick or a wave transition triggers a repaint.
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

  // Reuse the wave and ribbon paths across animation frames.
  final Path _backPath = Path();
  final Path _frontArc = Path();
  final Path _ribbonPath1 = Path();
  final Path _ribbonPath2 = Path();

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

  double _blend3(double login, double welcome, double signUp, double m) {
    if (m >= 0.0) {
      return lerpDouble(welcome, signUp, m)!;
    }
    return lerpDouble(welcome, login, -m)!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final phase = breatheAnimation.value * 2 * math.pi;
    final m = morphAnimation.value.clamp(-1.0, 1.0);
    final authAmount = m.abs();

    final sinP = math.sin(phase);
    final cosP = math.cos(phase);
    final breatheMain = sinP * 7.0;
    final breatheSide = cosP * 5.5;
    final breatheRim = math.sin(phase - 0.8) * 6.0;

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    final startY = _blend3(
      68 + breatheSide * 0.35,
      86 + breatheSide * 0.4,
      36 + breatheSide * 0.35,
      m,
    );

    final c1x = _blend3(w * 0.10, w * 0.08, w * 0.14, m);
    final c1y = _blend3(
      82 - breatheSide * 0.4,
      32 + breatheSide,
      14 + breatheMain * 0.6,
      m,
    );
    final c2x = _blend3(w * 0.22, w * 0.18, w * 0.26, m);
    final c2y = _blend3(
      80 + breatheMain * 0.4,
      26 + breatheSide * 0.5,
      18 + breatheSide * 0.4,
      m,
    );
    final p1x = _blend3(w * 0.34, w * 0.28, w * 0.38, m);
    final p1y = _blend3(
      60 + breatheSide * 0.25,
      42 - breatheSide * 0.3,
      44 - breatheSide * 0.2,
      m,
    );

    final c3x = _blend3(w * 0.48, w * 0.40, w * 0.52, m);
    final c3y = _blend3(
      36 - breatheMain * 0.4,
      2 + breatheMain,
      74 - breatheMain * 0.5,
      m,
    );
    final c4x = _blend3(w * 0.64, w * 0.60, w * 0.64, m);
    final c4y = _blend3(
      14 + breatheMain * 0.5,
      2 + breatheMain,
      80 + breatheSide * 0.5,
      m,
    );
    final p2x = _blend3(w * 0.78, w * 0.72, w * 0.76, m);
    final p2y = _blend3(
      24 - breatheSide * 0.25,
      42 + breatheSide * 0.3,
      62 + breatheSide * 0.3,
      m,
    );

    final c5x = _blend3(w * 0.86, w * 0.82, w * 0.86, m);
    final c5y = _blend3(
      30 + breatheSide * 0.4,
      26 - breatheSide * 0.5,
      48 - breatheSide * 0.4,
      m,
    );
    final c6x = _blend3(w * 0.94, w * 0.92, w * 0.94, m);
    final c6y = _blend3(
      38 - breatheMain * 0.4,
      32 - breatheSide,
      46 - breatheMain * 0.4,
      m,
    );
    final endY = _blend3(
      48 - breatheSide * 0.3,
      86 - breatheSide * 0.4,
      58 - breatheSide * 0.3,
      m,
    );

    _backPath
      ..reset()
      ..moveTo(0, startY)
      ..cubicTo(c1x, c1y, c2x, c2y, p1x, p1y)
      ..cubicTo(c3x, c3y, c4x, c4y, p2x, p2y)
      ..cubicTo(c5x, c5y, c6x, c6y, w, endY)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(_backPath, _getFillPaint(size));

    final rimOffset = lerpDouble(40, 34, authAmount)!;
    _frontArc
      ..reset()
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
    canvas.drawPath(_frontArc, _rimPaint);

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

    // Luminous bottom ribbons & warm orb glide smoothly behind the active GlassButton
    final ribbonBase = lerpDouble(0.90, 0.76, authAmount)!;
    final orbX = _blend3(
      w * 0.44 + sinP * 26,
      w * 0.74 + sinP * 14,
      w * 0.56 + sinP * 26,
      m,
    );

    _ribbonPath1
      ..reset()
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
    canvas.drawPath(_ribbonPath1, _ribbonWhitePaint);

    _ribbonPath2
      ..reset()
      ..moveTo(-20, h * (ribbonBase + 0.06) - cosP * 5)
      ..quadraticBezierTo(
        w * 0.45,
        h * (ribbonBase - 0.03) + sinP * 7,
        w + 20,
        h * (ribbonBase + 0.02) - cosP * 6,
      );
    canvas.drawPath(_ribbonPath2, _ribbonGoldPaint);

    canvas.drawCircle(
      Offset(orbX, h * ribbonBase + cosP * 6),
      lerpDouble(40, 44, authAmount)!,
      _orbPaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MorphingOrangeWavePainter oldDelegate) => false;
}

import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A dark, industrial menu backdrop.
///
/// The game screen has its own arena; this is only for menus and overlays, so
/// it stays quiet enough for Arabic text to remain readable.
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF151D25), Color(0xFF0B1015), Color(0xFF070A0D)],
            ),
          ),
        ),
        CustomPaint(painter: _BackgroundPainter()),
        ?child,
      ],
    );
  }
}

class _BackgroundPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(17);

    // Concrete panel joints.
    final minor = Paint()
      ..color = const Color(0x0AFFFFFF)
      ..strokeWidth = 1;
    final major = Paint()
      ..color = const Color(0x12FFFFFF)
      ..strokeWidth = 1;
    const step = 56.0;
    for (var x = 0.0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), ((x / step).round() % 4 == 0) ? major : minor);
    }
    for (var y = 0.0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), ((y / step).round() % 4 == 0) ? major : minor);
    }

    // A few darker plates break up the grid.
    final plate = Paint()..color = const Color(0x14000000);
    for (var i = 0; i < 5; i++) {
      final w = 120 + rng.nextDouble() * 260;
      final h = 80 + rng.nextDouble() * 180;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(rng.nextDouble() * size.width, rng.nextDouble() * size.height, w, h),
          const Radius.circular(4),
        ),
        plate,
      );
    }

    // Old blood, kept near the edges so text stays clean.
    final blood = Paint()..color = const Color(0x337F1D1D);
    final bloodDark = Paint()..color = const Color(0x227F1D1D);
    for (var i = 0; i < 7; i++) {
      final edge = i.isEven;
      final cx = edge ? rng.nextDouble() * size.width : (rng.nextBool() ? rng.nextDouble() * size.width * .22 : size.width * (.78 + rng.nextDouble() * .22));
      final cy = rng.nextDouble() * size.height;
      final r = 18 + rng.nextDouble() * 52;
      canvas.drawCircle(Offset(cx, cy), r, blood);
      for (var j = 0; j < 7; j++) {
        final a = rng.nextDouble() * math.pi * 2;
        final d = r * (.6 + rng.nextDouble() * 1.6);
        canvas.drawCircle(
          Offset(cx + math.cos(a) * d, cy + math.sin(a) * d),
          1.5 + rng.nextDouble() * 5,
          bloodDark,
        );
      }
    }

    // Hazard stripe at the very bottom.
    final stripe = Paint()..color = const Color(0x0DF6C445);
    const stripeWidth = 22.0;
    final bandTop = size.height - 16;
    for (var x = -size.height; x < size.width; x += stripeWidth * 2) {
      final path = Path()
        ..moveTo(x, bandTop)
        ..lineTo(x + stripeWidth, bandTop)
        ..lineTo(x + stripeWidth + 22, size.height)
        ..lineTo(x + 22, size.height)
        ..close();
      canvas.drawPath(path, stripe);
    }

    // Gentle vignette.
    final vignette = Paint()
      ..shader = RadialGradient(
        colors: [Colors.transparent, Colors.black.withValues(alpha: .55)],
        stops: const [.42, 1],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, vignette);

    // Fine dust.
    final dust = Paint()..color = const Color(0x18FFFFFF);
    for (var i = 0; i < 45; i++) {
      canvas.drawCircle(
        Offset(rng.nextDouble() * size.width, rng.nextDouble() * size.height),
        rng.nextDouble() * 1.1 + .25,
        dust,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

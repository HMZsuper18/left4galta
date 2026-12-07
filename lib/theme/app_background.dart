import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'app_colors.dart';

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
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF0E4B5E), Color(0xFF082C37), Color(0xFF061E26)],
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
    final rng = math.Random(7);
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [AppColors.teal.withValues(alpha: 0.32), Colors.transparent],
      ).createShader(Rect.fromLTWH(0, -size.height * .2, size.width, size.height * .9));
    canvas.drawRect(Offset.zero & size, glow);

    final cloud = Paint()..color = const Color(0x1A5EC4D6);
    for (var i = 0; i < 9; i++) {
      final center = Offset(rng.nextDouble() * size.width, rng.nextDouble() * size.height);
      canvas.drawOval(
        Rect.fromCenter(center: center, width: 260 + rng.nextDouble() * 420, height: 90 + rng.nextDouble() * 150),
        cloud,
      );
    }

    final ash = Paint()..color = const Color(0x55DFF7F3);
    for (var i = 0; i < 80; i++) {
      final p = Offset(rng.nextDouble() * size.width, rng.nextDouble() * size.height);
      canvas.drawCircle(p, rng.nextDouble() * 2.2 + .4, ash);
    }

    final line = Paint()
      ..color = const Color(0x22FFF8E8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final c = Offset(size.width * .77, size.height * .2);
    canvas.drawCircle(c, 86, line);
    for (final a in [0.0, math.pi / 2, math.pi, 3 * math.pi / 2]) {
      final d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(c + d * 98, c + d * 130, line);
    }

    final vignette = Paint()
      ..shader = RadialGradient(
        colors: [Colors.transparent, Colors.black.withValues(alpha: .38)],
        stops: const [.52, 1],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, vignette);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

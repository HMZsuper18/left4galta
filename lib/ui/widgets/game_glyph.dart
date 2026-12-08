import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'galta_icons.dart';

/// Original line-art icon set used by the game UI.
///
/// The shapes are deliberately drawn here instead of using Material icons so
/// that buttons read as part of the game, not as an Android settings screen.
enum GameGlyphType {
  pause,
  play,
  move,
  target,
  gun,
  hand,
  reload,
  cross,
  bullet,
  mags,
  skull,
  users,
  settings,
  back,
  close,
  lock,
  check,
  star,
  plus,
  join,
  trophy,
  home,
  arrowRight,
  warning,
  fire,
  shield,
}

class GameGlyph extends StatelessWidget {
  const GameGlyph(
    this.type, {
    super.key,
    this.size = 24,
    this.color = Colors.white,
    this.strokeWidth = 1.8,
  });

  final GameGlyphType type;
  final double size;
  final Color color;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    final galta = switch (type) {
      GameGlyphType.pause => 'pause',
      GameGlyphType.hand => 'interact',
      GameGlyphType.reload => 'reload',
      GameGlyphType.fire => 'fire',
      GameGlyphType.settings => 'settings',
      GameGlyphType.back => 'back',
      GameGlyphType.close => 'close',
      _ => null,
    };
    if (galta != null) return GaltaIcon(galta, size: size);
    return CustomPaint(
      size: Size.square(size),
      painter: _GlyphPainter(type, color, strokeWidth),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.type, this.color, this.strokeWidth);

  final GameGlyphType type;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 24.0;
    canvas.save();
    canvas.scale(scale, scale);

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    switch (type) {
      case GameGlyphType.pause:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(6.5, 5, 4, 14),
            const Radius.circular(1.4),
          ),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(13.5, 5, 4, 14),
            const Radius.circular(1.4),
          ),
          fill,
        );
      case GameGlyphType.play:
        canvas.drawPath(
          Path()
            ..moveTo(7.5, 4.5)
            ..lineTo(19.5, 12)
            ..lineTo(7.5, 19.5)
            ..close(),
          fill,
        );
      case GameGlyphType.move:
        // Four fat arrows and a solid hub. The old thin ring made the whole
        // glyph collapse into a diamond at 24 px.
        for (var i = 0; i < 4; i++) {
          canvas.save();
          canvas.translate(12, 12);
          canvas.rotate(i * math.pi / 2);
          canvas.drawPath(
            Path()
              ..moveTo(0, -10.6)
              ..lineTo(4.8, -4.4)
              ..lineTo(-4.8, -4.4)
              ..close(),
            fill,
          );
          canvas.restore();
        }
        canvas.drawCircle(const Offset(12, 12), 3.2, fill);
      case GameGlyphType.target:
        final heavy = Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth * 1.5
          ..strokeCap = StrokeCap.round;
        canvas.drawCircle(const Offset(12, 12), 6.2, heavy);
        canvas.drawLine(const Offset(12, 1.6), const Offset(12, 5.0), heavy);
        canvas.drawLine(const Offset(12, 19.0), const Offset(12, 22.4), heavy);
        canvas.drawLine(const Offset(1.6, 12), const Offset(5.0, 12), heavy);
        canvas.drawLine(const Offset(19.0, 12), const Offset(22.4, 12), heavy);
        canvas.drawCircle(const Offset(12, 12), 2.8, fill);
      case GameGlyphType.mags:
        // Two spare magazines, drawn as a solid pair. Reads at 10 dp where a
        // slash between loaded rounds and magazines did not.
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(4.6, 6.0, 6.4, 12.0),
            const Radius.circular(1.6),
          ),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(13.0, 8.4, 6.4, 9.6),
            const Radius.circular(1.6),
          ),
          fill,
        );
        canvas.drawRect(
          const Rect.fromLTWH(5.4, 9.4, 4.8, 1.6),
          Paint()..color = const Color(0x66000000),
        );
      case GameGlyphType.gun:
        canvas.drawPath(
          Path()
            ..moveTo(2.5, 7.6)
            ..lineTo(16.8, 7.6)
            ..lineTo(21.5, 9.2)
            ..lineTo(21.5, 11.4)
            ..lineTo(13.7, 11.4)
            ..lineTo(12.6, 16.3)
            ..lineTo(8.1, 16.3)
            ..lineTo(9.2, 11.4)
            ..lineTo(2.5, 11.4)
            ..close(),
          fill,
        );
        canvas.drawLine(
          const Offset(5.4, 14.2),
          const Offset(9.8, 14.2),
          stroke,
        );
        canvas.drawLine(
          const Offset(16.2, 6.4),
          const Offset(18.1, 6.4),
          stroke,
        );
      case GameGlyphType.hand:
        // Solid gloved hand with an ink outline. The outline is what makes it
        // read as game art instead of a thin app glyph at thumb size.
        var merged = Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(7.0, 10.2, 10.2, 9.2),
              const Radius.circular(3.0),
            ),
          );
        for (final f in <List<double>>[
          [7.6, 4.6, 3.2, 8.0],
          [11.0, 3.4, 3.3, 9.0],
          [14.5, 4.2, 3.2, 8.2],
          [17.8, 6.4, 2.9, 6.0],
        ]) {
          merged = Path.combine(
            PathOperation.union,
            merged,
            Path()
              ..addRRect(
                RRect.fromRectAndRadius(
                  Rect.fromLTWH(f[0], f[1], f[2], f[3]),
                  Radius.circular(f[2] / 2),
                ),
              ),
          );
        }
        merged = Path.combine(
          PathOperation.union,
          merged,
          Path()
            ..addRRect(
              RRect.fromRectAndRadius(
                const Rect.fromLTWH(2.6, 9.6, 6.4, 4.2),
                const Radius.circular(2.1),
              ),
            ),
        );
        canvas.drawPath(
          merged,
          Paint()
            ..color = const Color(0xFF0A0E13)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6
            ..strokeJoin = StrokeJoin.round,
        );
        canvas.drawPath(merged, fill);
        canvas.drawLine(
          const Offset(8.2, 16.6),
          const Offset(16.0, 16.6),
          Paint()
            ..color = const Color(0x5510151B)
            ..strokeWidth = 1.2
            ..strokeCap = StrokeCap.round,
        );
      case GameGlyphType.reload:
        // Circular arrow around an angled magazine with a visible round on
        // top. Chunky ink outline and a wide arc so it reads as a game icon,
        // not a thin system refresh glyph.
        final ink = Paint()
          ..color = const Color(0xFF0A0E13)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.0
          ..strokeCap = StrokeCap.round;
        const arcRect = Rect.fromLTWH(3.2, 3.2, 17.6, 17.6);
        canvas.drawArc(arcRect, -1.15, 4.9, false, ink);
        canvas.drawArc(
          arcRect,
          -1.15,
          4.9,
          false,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6
            ..strokeCap = StrokeCap.round,
        );
        final arrow = Path()
          ..moveTo(21.4, 2.8)
          ..lineTo(22.1, 10.6)
          ..lineTo(14.2, 8.2)
          ..close();
        canvas.drawPath(
          arrow,
          Paint()
            ..color = const Color(0xFF0A0E13)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.0
            ..strokeJoin = StrokeJoin.round,
        );
        canvas.drawPath(arrow, fill);
        final mag = Path()
          ..moveTo(9.5, 8.2)
          ..lineTo(14.8, 8.2)
          ..lineTo(14.0, 17.0)
          ..quadraticBezierTo(12.0, 18.0, 10.0, 17.0)
          ..close();
        canvas.drawPath(
          mag,
          Paint()
            ..color = const Color(0xFF0A0E13)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6
            ..strokeJoin = StrokeJoin.round,
        );
        canvas.drawPath(mag, fill);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(10.7, 5.1, 2.8, 3.2),
            const Radius.circular(1.3),
          ),
          fill,
        );
        canvas.drawLine(
          const Offset(10.6, 11.2),
          const Offset(14.0, 11.2),
          Paint()
            ..color = const Color(0xFF0A0E13)
            ..strokeWidth = 1.6,
        );
      case GameGlyphType.cross:
        final thick = Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.4
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(const Offset(12, 4.2), const Offset(12, 19.8), thick);
        canvas.drawLine(const Offset(4.2, 12), const Offset(19.8, 12), thick);
      case GameGlyphType.bullet:
        canvas.drawPath(
          Path()
            ..moveTo(10.2, 3.6)
            ..quadraticBezierTo(12, 1.8, 13.8, 3.6)
            ..lineTo(13.8, 18.5)
            ..lineTo(10.2, 18.5)
            ..close(),
          fill,
        );
        canvas.drawLine(
          const Offset(9.8, 19.8),
          const Offset(14.2, 19.8),
          stroke,
        );
      case GameGlyphType.skull:
        canvas.drawPath(
          Path()
            ..moveTo(5.2, 11.2)
            ..cubicTo(5.2, 4.6, 8.0, 3.0, 12, 3.0)
            ..cubicTo(16.0, 3.0, 18.8, 4.6, 18.8, 11.2)
            ..lineTo(18.8, 13.0)
            ..lineTo(16.0, 14.8)
            ..lineTo(16.0, 19.4)
            ..lineTo(8.0, 19.4)
            ..lineTo(8.0, 14.8)
            ..lineTo(5.2, 13.0)
            ..close(),
          stroke,
        );
        canvas.drawCircle(const Offset(9.2, 11.2), 1.7, fill);
        canvas.drawCircle(const Offset(14.8, 11.2), 1.7, fill);
        canvas.drawPath(
          Path()
            ..moveTo(12, 13.2)
            ..lineTo(10.8, 15.5)
            ..lineTo(13.2, 15.5)
            ..close(),
          fill,
        );
        canvas.drawLine(
          const Offset(9.4, 17.0),
          const Offset(9.4, 19.0),
          stroke,
        );
        canvas.drawLine(const Offset(12, 17.0), const Offset(12, 19.0), stroke);
        canvas.drawLine(
          const Offset(14.6, 17.0),
          const Offset(14.6, 19.0),
          stroke,
        );
      case GameGlyphType.users:
        canvas.drawCircle(const Offset(9, 8.4), 3.2, stroke);
        canvas.drawCircle(const Offset(16.6, 9.4), 2.4, stroke);
        canvas.drawArc(
          const Rect.fromLTWH(3.0, 12.6, 12.0, 8.4),
          math.pi,
          math.pi,
          false,
          stroke,
        );
        canvas.drawArc(
          const Rect.fromLTWH(12.6, 13.8, 8.2, 6.4),
          math.pi,
          math.pi,
          false,
          stroke,
        );
      case GameGlyphType.settings:
        canvas.drawCircle(const Offset(12, 12), 3.4, stroke);
        canvas.drawCircle(const Offset(12, 12), 6.8, stroke);
        for (var i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          canvas.drawLine(
            Offset(12 + math.cos(a) * 7.4, 12 + math.sin(a) * 7.4),
            Offset(12 + math.cos(a) * 10.1, 12 + math.sin(a) * 10.1),
            stroke,
          );
        }
      case GameGlyphType.back:
        canvas.drawPath(
          Path()
            ..moveTo(14.8, 4.6)
            ..lineTo(7.4, 12)
            ..lineTo(14.8, 19.4),
          stroke,
        );
      case GameGlyphType.close:
        canvas.drawLine(
          const Offset(5.4, 5.4),
          const Offset(18.6, 18.6),
          stroke,
        );
        canvas.drawLine(
          const Offset(18.6, 5.4),
          const Offset(5.4, 18.6),
          stroke,
        );
      case GameGlyphType.lock:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(5.0, 10.2, 14.0, 10.4),
            const Radius.circular(2.4),
          ),
          stroke,
        );
        canvas.drawArc(
          const Rect.fromLTWH(7.8, 3.4, 8.4, 11.2),
          math.pi,
          math.pi,
          false,
          stroke,
        );
        canvas.drawCircle(const Offset(12, 15.2), 1.4, fill);
      case GameGlyphType.check:
        canvas.drawPath(
          Path()
            ..moveTo(4.6, 12.4)
            ..lineTo(9.8, 17.6)
            ..lineTo(19.4, 6.4),
          stroke,
        );
      case GameGlyphType.star:
        final path = Path();
        for (var i = 0; i < 10; i++) {
          final a = -math.pi / 2 + i * math.pi / 5;
          final r = i.isEven ? 9.2 : 4.0;
          final p = Offset(12 + math.cos(a) * r, 12 + math.sin(a) * r);
          if (i == 0) {
            path.moveTo(p.dx, p.dy);
          } else {
            path.lineTo(p.dx, p.dy);
          }
        }
        path.close();
        canvas.drawPath(path, fill);
      case GameGlyphType.plus:
        canvas.drawLine(const Offset(12, 4.8), const Offset(12, 19.2), stroke);
        canvas.drawLine(const Offset(4.8, 12), const Offset(19.2, 12), stroke);
      case GameGlyphType.join:
        canvas.drawPath(
          Path()
            ..moveTo(5.0, 4.6)
            ..lineTo(12.4, 4.6)
            ..lineTo(12.4, 19.4)
            ..lineTo(5.0, 19.4),
          stroke,
        );
        canvas.drawLine(const Offset(10.4, 12), const Offset(21.0, 12), stroke);
        canvas.drawPath(
          Path()
            ..moveTo(17.4, 8.4)
            ..lineTo(21.2, 12)
            ..lineTo(17.4, 15.6),
          stroke,
        );
      case GameGlyphType.trophy:
        canvas.drawPath(
          Path()
            ..moveTo(7.0, 3.8)
            ..lineTo(17.0, 3.8)
            ..lineTo(16.2, 10.2)
            ..quadraticBezierTo(15.6, 14.2, 12.0, 14.6)
            ..quadraticBezierTo(8.4, 14.2, 7.8, 10.2)
            ..close(),
          stroke,
        );
        canvas.drawArc(
          const Rect.fromLTWH(2.6, 4.4, 5.2, 6.8),
          math.pi / 2,
          math.pi,
          false,
          stroke,
        );
        canvas.drawArc(
          const Rect.fromLTWH(16.2, 4.4, 5.2, 6.8),
          -math.pi / 2,
          math.pi,
          false,
          stroke,
        );
        canvas.drawLine(const Offset(12, 14.6), const Offset(12, 18.4), stroke);
        canvas.drawLine(
          const Offset(7.8, 20.2),
          const Offset(16.2, 20.2),
          stroke,
        );
      case GameGlyphType.home:
        canvas.drawPath(
          Path()
            ..moveTo(3.2, 11.2)
            ..lineTo(12, 3.6)
            ..lineTo(20.8, 11.2)
            ..lineTo(18.4, 11.2)
            ..lineTo(18.4, 20.2)
            ..lineTo(5.6, 20.2)
            ..lineTo(5.6, 11.2)
            ..close(),
          stroke,
        );
      case GameGlyphType.arrowRight:
        canvas.drawPath(
          Path()
            ..moveTo(9.2, 5.2)
            ..lineTo(16.6, 12)
            ..lineTo(9.2, 18.8),
          stroke,
        );
      case GameGlyphType.warning:
        canvas.drawPath(
          Path()
            ..moveTo(12, 3.4)
            ..lineTo(21.6, 20.4)
            ..lineTo(2.4, 20.4)
            ..close(),
          stroke,
        );
        canvas.drawLine(const Offset(12, 9.2), const Offset(12, 14.4), stroke);
        canvas.drawCircle(const Offset(12, 17.4), 1.0, fill);
      case GameGlyphType.fire:
        canvas.drawPath(
          Path()
            ..moveTo(12.6, 2.8)
            ..cubicTo(12.0, 7.4, 8.0, 9.2, 8.0, 13.4)
            ..cubicTo(8.0, 17.6, 10.6, 20.8, 14.4, 20.8)
            ..cubicTo(18.0, 20.8, 20.2, 18.2, 20.2, 14.8)
            ..cubicTo(20.2, 11.2, 17.2, 9.0, 16.2, 5.4)
            ..cubicTo(15.4, 8.0, 14.2, 9.0, 13.4, 9.8)
            ..cubicTo(13.0, 7.4, 13.2, 4.8, 12.6, 2.8)
            ..close(),
          fill,
        );
      case GameGlyphType.shield:
        canvas.drawPath(
          Path()
            ..moveTo(12, 2.8)
            ..lineTo(20.4, 6.2)
            ..lineTo(20.4, 12.6)
            ..quadraticBezierTo(20.4, 18.4, 12, 21.4)
            ..quadraticBezierTo(3.6, 18.4, 3.6, 12.6)
            ..lineTo(3.6, 6.2)
            ..close(),
          stroke,
        );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GlyphPainter oldDelegate) {
    return oldDelegate.type != type ||
        oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

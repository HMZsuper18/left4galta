import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/game_data.dart';
import 'game_glyph.dart';

/// Draws only the pixels of a weapon inside its 256 px atlas square.
/// The plain [Image.asset] used before showed the whole square, so the gun
/// looked like a tiny stamp floating in the HUD slot.
class WeaponIcon extends StatefulWidget {
  const WeaponIcon(this.weaponId, {super.key, this.size = 28});

  final String weaponId;
  final double size;

  @override
  State<WeaponIcon> createState() => _WeaponIconState();
}

class _WeaponIconState extends State<WeaponIcon> {
  static final Map<String, ui.Image> _cache = {};
  ui.Image? _image;
  Rect? _frame;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant WeaponIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.weaponId != widget.weaponId) _load();
  }

  Future<void> _load() async {
    final weapon = GameData.instance.weapons[widget.weaponId];
    if (weapon == null) return;
    final frame = GameData.instance.weaponFrames[widget.weaponId];
    var image = _cache[weapon.texture];
    if (image == null) {
      final data =
          await rootBundle.load('assets/sprites/runtime/weapons/${weapon.texture}');
      final codec =
          await ui.instantiateImageCodec(data.buffer.asUint8List());
      image = (await codec.getNextFrame()).image;
      _cache[weapon.texture] = image;
    }
    if (!mounted) return;
    setState(() {
      _image = image;
      _frame = frame;
    });
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) {
      return GameGlyph(GameGlyphType.gun, size: widget.size * .9);
    }
    return CustomPaint(
      size: Size.square(widget.size),
      painter: _WeaponPainter(image, _frame),
    );
  }
}

class _WeaponPainter extends CustomPainter {
  _WeaponPainter(this.image, this.frame);

  final ui.Image image;
  final Rect? frame;

  @override
  void paint(Canvas canvas, Size size) {
    final src = frame ??
        Rect.fromLTWH(
          0,
          0,
          image.width.toDouble(),
          image.height.toDouble(),
        );
    final scale = math.min(
      size.width / src.width,
      size.height / src.height,
    );
    final w = src.width * scale;
    final h = src.height * scale;
    final dst = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: w,
      height: h,
    );
    // Every slot gets an ink rim. Without it a pale weapon (the pistol is
    // nearly the same value as the cream plate) disappeared into the HUD.
    final rim = Paint()
      ..colorFilter = const ColorFilter.mode(
        Color(0xFF17110C),
        BlendMode.srcIn,
      )
      ..filterQuality = FilterQuality.low;
    final r = (size.width / 26).clamp(0.7, 1.0);
    for (final offset in [
      Offset(-r, 0),
      Offset(r, 0),
      Offset(0, -r),
      Offset(0, r),
    ]) {
      canvas.drawImageRect(image, src, dst.shift(offset), rim);
    }
    canvas.drawImageRect(
      image,
      src,
      dst,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(covariant _WeaponPainter old) =>
      old.image != image || old.frame != frame;
}

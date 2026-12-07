import 'dart:ui';

class WeaponData {
  const WeaponData({
    required this.id,
    required this.nameAr,
    required this.damage,
    required this.fireInterval,
    required this.magSize,
    required this.magazines,
    required this.reloadTime,
    required this.spreadDeg,
    required this.pellets,
    required this.rangePx,
    required this.projectileSpeed,
    required this.explosionRadius,
    required this.automatic,
    required this.texture,
    required this.tint,
  });

  final String id;
  final String nameAr;
  final double damage;
  final double fireInterval;
  final int magSize;
  final int magazines;
  final double reloadTime;
  final double spreadDeg;
  final int pellets;
  final double rangePx;
  final double projectileSpeed;
  final double explosionRadius;
  final bool automatic;
  final String texture;
  final Color tint;

  factory WeaponData.fromJson(Map<String, dynamic> json) {
    final tint = (json['tint'] as List?)?.cast<num>() ?? const [255, 255, 255, 255];
    return WeaponData(
      id: json['id'] as String,
      nameAr: json['name_ar'] as String,
      damage: (json['damage'] as num).toDouble(),
      fireInterval: (json['fire_interval'] as num).toDouble(),
      magSize: (json['mag_size'] as num).toInt(),
      magazines: (json['magazines'] as num).toInt(),
      reloadTime: (json['reload_time'] as num).toDouble(),
      spreadDeg: (json['spread_deg'] as num).toDouble(),
      pellets: (json['pellets'] as num).toInt(),
      rangePx: (json['range_px'] as num).toDouble(),
      projectileSpeed: (json['projectile_speed'] as num).toDouble(),
      explosionRadius: (json['explosion_radius'] as num).toDouble(),
      automatic: json['automatic'] as bool? ?? false,
      texture: json['texture'] as String,
      tint: Color.fromARGB(
        tint.length > 3 ? tint[3].toInt() : 255,
        tint[0].toInt(),
        tint[1].toInt(),
        tint[2].toInt(),
      ),
    );
  }
}

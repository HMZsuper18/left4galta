import 'dart:ui';

class ZombieData {
  const ZombieData({
    required this.id,
    required this.nameAr,
    required this.tier,
    required this.baseHp,
    required this.baseSpeed,
    required this.baseDamage,
    required this.attackRange,
    required this.attackCooldown,
    required this.radius,
    required this.scaleMul,
    required this.texture,
    required this.tint,
    required this.behavior,
  });

  final String id;
  final String nameAr;
  final int tier;
  final double baseHp;
  final double baseSpeed;
  final double baseDamage;
  final double attackRange;
  final double attackCooldown;
  final double radius;
  final double scaleMul;
  final String texture;
  final Color tint;
  final String behavior;

  factory ZombieData.fromJson(Map<String, dynamic> json) {
    final tint = (json['tint'] as List?)?.cast<num>() ?? const [255, 255, 255, 255];
    return ZombieData(
      id: json['id'] as String,
      nameAr: json['name_ar'] as String,
      tier: (json['tier'] as num).toInt(),
      baseHp: (json['base_hp'] as num).toDouble(),
      baseSpeed: (json['base_speed'] as num).toDouble(),
      baseDamage: (json['base_damage'] as num).toDouble(),
      attackRange: (json['attack_range'] as num).toDouble(),
      attackCooldown: (json['attack_cooldown'] as num).toDouble(),
      radius: (json['radius'] as num).toDouble(),
      scaleMul: (json['scale_mul'] as num).toDouble(),
      texture: json['texture'] as String,
      tint: Color.fromARGB(
        tint.length > 3 ? tint[3].toInt() : 255,
        tint[0].toInt(),
        tint[1].toInt(),
        tint[2].toInt(),
      ),
      behavior: (json['behavior'] as String?)?.replaceAll('.gd', '') ?? 'normal',
    );
  }
}

import 'dart:ui';

/// One archetype's animation strip: 11 frames of [cell] px laid out left to
/// right as walk (4), attack (3) and death (4). Kept in one image so the horde
/// can still batch every zombie of a type into a single drawAtlas call.
class ZombieAnimSpec {
  const ZombieAnimSpec({
    required this.cell,
    required this.columns,
    required this.walk,
    required this.attack,
    required this.death,
    required this.walkFps,
    required this.attackFps,
    required this.deathFps,
    required this.deathHoldFrames,
  });

  final double cell;
  final int columns;
  final int walk;
  final int attack;
  final int death;
  final double walkFps;
  final double attackFps;
  final double deathFps;
  final int deathHoldFrames;

  int get totalFrames => walk + attack + death;
  int get walkStart => 0;
  int get attackStart => walk;
  int get deathStart => walk + attack;

  /// Time the last death frame is held after the sequence ends.
  double get deathHold => deathHoldFrames / deathFps;

  static ZombieAnimSpec fromJson(Map<String, dynamic> json) {
    final states = (json['states'] as Map).cast<String, dynamic>();
    final walk = (states['walk'] as Map).cast<String, dynamic>();
    final attack = (states['attack'] as Map).cast<String, dynamic>();
    final death = (states['death'] as Map).cast<String, dynamic>();
    return ZombieAnimSpec(
      cell: (json['frameSize'] as num).toDouble(),
      columns: (json['columns'] as num?)?.toInt() ?? 6,
      walk: (walk['frames'] as num?)?.toInt() ?? 4,
      attack: (attack['frames'] as num?)?.toInt() ?? 3,
      death: (death['frames'] as num?)?.toInt() ?? 4,
      walkFps: (walk['fps'] as num).toDouble(),
      attackFps: (attack['fps'] as num).toDouble(),
      deathFps: (death['fps'] as num).toDouble(),
      deathHoldFrames: (json['deathHold'] as num?)?.toInt() ?? 3,
    );
  }
}

class ZombieAnim {
  const ZombieAnim({required this.image, required this.spec});

  final Image image;
  final ZombieAnimSpec spec;

  Rect rectFor(int slot) {
    final cell = spec.cell > 0 ? spec.cell : image.width.toDouble();
    return Rect.fromLTWH(
      (slot % spec.columns) * cell,
      (slot ~/ spec.columns) * cell,
      cell,
      cell,
    );
  }

  /// A static image reused for every state, used only when an atlas is
  /// missing so a bad asset degrades to the old look instead of crashing.
  factory ZombieAnim.single(Image image) => ZombieAnim(
    image: image,
    spec: const ZombieAnimSpec(
      cell: 0,
      columns: 1,
      walk: 1,
      attack: 1,
      death: 1,
      walkFps: 0,
      attackFps: 0,
      deathFps: 0,
      deathHoldFrames: 0,
    ),
  );

  int walkSlot(double phase) {
    final count = spec.walk;
    if (count <= 1) return spec.walkStart;
    return spec.walkStart + walkFrameIndex(phase, count);
  }

  /// Attack frames are driven by the remaining attack timer, so every client
  /// plays the same lunge from the synced value.
  int attackSlot(double remaining, double duration) {
    final count = spec.attack;
    if (count <= 1 || duration <= 0) return spec.attackStart;
    return spec.attackStart + attackFrameIndex(remaining, duration, count);
  }

  /// Death frames advance at [ZombieAnimSpec.deathFps] and hold on the last
  /// frame for [ZombieAnimSpec.deathHoldFrames] frames.
  int deathSlot(double elapsed) {
    final count = spec.death;
    if (count <= 1 || spec.deathFps <= 0) return spec.deathStart;
    return spec.deathStart + deathFrameIndex(
      elapsed,
      count,
      spec.deathFps,
      spec.deathHoldFrames,
    );
  }
}

/// Pure frame selection, kept out of the renderer so it is cheap to test.
int walkFrameIndex(double phase, int count) {
  final i = phase.floor() % count;
  return i < 0 ? i + count : i;
}

int attackFrameIndex(double remaining, double duration, int count) {
  final p = (1 - remaining / duration).clamp(0.0, 1.0);
  return (p * count).floor().clamp(0, count - 1);
}

int deathFrameIndex(double elapsed, int count, double fps, int holdFrames) {
  final i = (elapsed * fps).floor().clamp(0, count - 1 + holdFrames);
  return i >= count ? count - 1 : i;
}

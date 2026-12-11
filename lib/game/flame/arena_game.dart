import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../../services/game_data.dart';
import '../../models/zombie_anim.dart';
import '../match_session.dart';
import '../simulation.dart';
import '../match_state.dart';

class ArenaGame extends FlameGame {
  ArenaGame(this.session) : super(world: World(), camera: CameraComponent());

  final MatchSession session;
  final Map<int, _PlayerView> _players = {};
  final Map<int, _ZombieView> _zombies = {};
  final Map<int, _PickupView> _pickups = {};
  late final _OverlayView _overlay;
  late final _HordeView _horde;
  ui.Image? _shadowImage;
  Sprite? _floor;
  Sprite? _wall;
  final Map<String, Sprite> _playerSprites = {};
  final Map<String, Sprite> _zombieSprites = {};
  final Map<String, ZombieAnim> _zombieAnims = {};
  /// Fraction of the square canvas that the visible body actually fills.
  /// The 512 px art carries a lot of empty space, so a 72 px box drew a 29 px
  /// pawn. Sizing is normalised by the visible body, not the canvas.
  final Map<String, double> _playerFrac = {};
  final Map<String, double> _zombieFrac = {};
  final Map<String, Sprite> _weaponSprites = {};

  @override
  Color backgroundColor() => const Color(0xFF18322A);

  @override
  Future<void> onLoad() async {
    images.prefix = 'assets/';
    _floor = await _sprite('sprites/runtime/tiles/floor_grass.png');
    _wall = await _sprite('sprites/runtime/tiles/wall_dark.png');
    for (final texture
        in GameData.instance.zombies.values.map((z) => z.texture).toSet()) {
      _zombieSprites[texture] =
          await _smallSprite('sprites/runtime/characters/$texture', target: 160);
      _zombieFrac[texture] = await _bodyHeightFraction(_zombieSprites[texture]!);
    }
    for (final entry in GameData.instance.animSpecs.entries) {
      try {
        final image =
            await images.load('sprites/runtime/zombies/anim/${entry.key}.png');
        _zombieAnims[entry.key] = ZombieAnim(image: image, spec: entry.value);
      } catch (_) {
        // Missing atlas: the still sprite stays as the fallback below.
      }
    }
    for (final name in [
      'player_soldier',
      'player_survivor',
      'player_woman',
      'player_blue',
    ]) {
      _playerSprites[name] =
          await _smallSprite('sprites/runtime/characters/$name.png', target: 128);
      _playerFrac[name] = await _bodyHeightFraction(_playerSprites[name]!);
    }
    for (final weapon in GameData.instance.weapons.values) {
      _weaponSprites[weapon.id] = await _smallSprite(
        'sprites/runtime/weapons/${weapon.texture}',
        frame: GameData.instance.weaponFrames[weapon.id],
        target: 96,
      );
    }
    final map = await _bakeMap();
    world.add(_MapView(map, this));
    _overlay = _OverlayView(session);
    world.add(_overlay);
    _shadowImage = await _bakeShadow();
    _horde = _HordeView(this);
    world.add(_horde);
    _syncEntities(force: true);
    camera.viewfinder.anchor = Anchor.center;
    camera.viewfinder.zoom = 1;
    _followLocal(force: true);
  }

  Future<Sprite> _sprite(String path, {ui.Rect? frame}) async {
    final image = await images.load(path);
    if (frame == null) return Sprite(image);
    return Sprite(
      image,
      srcPosition: Vector2(frame.left, frame.top),
      srcSize: Vector2(frame.width, frame.height),
    );
  }

  /// Decode once and keep a small copy. A 512 px sprite drawn at 47-64 px was
  /// uploading a 512 px texture every frame; a 128-160 px copy cuts that cost
  /// by 10-16x without a visible loss at gameplay size.
  Future<Sprite> _smallSprite(
    String path, {
    ui.Rect? frame,
    required int target,
  }) async {
    final full = await _sprite(path, frame: frame);
    final src = full.src;
    final aspect = src.width / src.height;
    final w = aspect >= 1 ? target : (target * aspect).round();
    final h = aspect >= 1 ? (target / aspect).round() : target;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawImageRect(
      full.image,
      src,
      ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.high,
    );
    final image = await recorder.endRecording().toImage(w, h);
    return Sprite(image);
  }

  /// Visible height of the body as a fraction of the image height.
  /// Used to draw the actor at a real on-screen size instead of sizing the
  /// empty canvas around it.
  Future<double> _bodyHeightFraction(Sprite sprite) async {
    final data = await sprite.image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return 1;
    final bytes = data.buffer.asUint8List();
    final w = sprite.image.width;
    final h = sprite.image.height;
    var top = h;
    var bottom = -1;
    for (var y = 0; y < h; y++) {
      final row = y * w * 4;
      for (var x = 0; x < w; x++) {
        if (bytes[row + x * 4 + 3] > 12) {
          if (y < top) top = y;
          if (y > bottom) bottom = y;
        }
      }
    }
    if (bottom < top) return 1;
    return (bottom - top + 1) / h;
  }

  /// Bake the 540-tile floor and every wall into one image. Re-drawing each
  /// tile with a modulate colour filter every frame was the largest raster
  /// cost in the game.
  Future<ui.Image> _bakeMap() async {
    final arena = session.arena;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final floor = _floor!;
    final tile = floor.srcSize;
    final floorPaint = ui.Paint()
      ..colorFilter = const ui.ColorFilter.mode(
        Color(0xFF2A4B35),
        ui.BlendMode.modulate,
      );
    for (var y = 0.0; y < arena.height; y += tile.y) {
      for (var x = 0.0; x < arena.width; x += tile.x) {
        canvas.drawImageRect(
          floor.image,
          floor.src,
          ui.Rect.fromLTWH(x, y, tile.x, tile.y),
          floorPaint,
        );
      }
    }
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, arena.width, arena.height),
      ui.Paint()..color = const Color(0x55061E26),
    );
    final wall = _wall!;
    final wallPaint = ui.Paint()
      ..colorFilter = const ui.ColorFilter.mode(
        Color(0xFF45514A),
        ui.BlendMode.modulate,
      );
    final wallFill = ui.Paint()..color = const Color(0xFF071D24);
    final wallEdge = ui.Paint()
      ..color = const Color(0x66F0A34A)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 3;
    for (final rect in arena.walls) {
      canvas.drawImageRect(wall.image, wall.src, rect, wallPaint);
      canvas.drawRect(rect, wallFill);
      canvas.drawRect(rect, wallEdge);
    }
    return recorder.endRecording().toImage(
      arena.width.round(),
      arena.height.round(),
    );
  }

  /// One small soft ellipse, reused for every zombie shadow in a single
  /// drawAtlas call instead of one oval draw per zombie.
  Future<ui.Image> _bakeShadow() async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawOval(
      const Rect.fromLTWH(0, 0, 64, 32),
      ui.Paint()..color = const Color(0x44000000),
    );
    return recorder.endRecording().toImage(64, 32);
  }

  @override
  void update(double dt) {
    super.update(dt);
    _syncEntities();
    _followLocal();
  }

  void _addCorpse(_ZombieView view) {
    final radius = view.data.radius as double;
    final thickness = (radius * 1.9).clamp(30.0, 88.0);
    final side = (thickness / view.bodyFrac).clamp(44.0, 300.0);
    world.add(
      _CorpseView(
        view.anim,
        view.position.clone(),
        view.angle,
        side,
        radius,
      ),
    );
  }

  ZombieAnim? _animFor(String texture) {
    final archetype = texture.replaceAll('.png', '');
    final anim = _zombieAnims[archetype];
    if (anim != null) return anim;
    final still = _zombieSprites[texture];
    return still == null ? null : ZombieAnim.single(still.image);
  }

  void _syncEntities({bool force = false}) {
    final state = session.state;
    for (final player in state.players.values) {
      var view = _players[player.id];
      if (view == null) {
        final name = [
          'player_soldier',
          'player_survivor',
          'player_woman',
          'player_blue',
        ][player.id % 4];
        view = _PlayerView(
          session,
          player,
          _playerSprites[name]!,
          _playerFrac[name] ?? .45,
          player.id == state.localId,
        );
        _players[player.id] = view;
        world.add(view);
      }
      view.updateFromState(player, force);
    }
    for (final id in _players.keys.toList()) {
      if (!state.players.containsKey(id)) {
        _players.remove(id)?.removeFromParent();
      }
    }
    for (final zombie in state.zombies.values) {
      var view = _zombies[zombie.zid];
      if (view == null) {
        final data = GameData.instance.zombies[zombie.dataId];
        if (data == null || _zombieSprites.isEmpty) continue;
        final texture = _zombieSprites.containsKey(data.texture)
            ? data.texture
            : _zombieSprites.keys.first;
        final anim = _animFor(texture);
        if (anim == null) continue;
        view = _ZombieView(
          zombie,
          anim,
          _zombieFrac[texture] ?? .6,
          data,
        );
        _zombies[zombie.zid] = view;
        world.add(view);
      }
      view.updateFromState(zombie, force);
    }
    for (final id in _zombies.keys.toList()) {
      if (!state.zombies.containsKey(id)) {
        final view = _zombies.remove(id);
        if (view != null) {
          if (view.zombie.hp <= 0) _addCorpse(view);
          view.removeFromParent();
        }
      }
    }
    for (final pickup in state.pickups.values) {
      if (!pickup.visible) {
        _pickups.remove(pickup.id)?.removeFromParent();
        continue;
      }
      var view = _pickups[pickup.id];
      if (view == null) {
        final sprite =
            _weaponSprites[pickup.weaponId] ?? _weaponSprites['pistol'];
        if (sprite == null) continue;
        view = _PickupView(session, pickup, sprite, pickup.kind == 'molotov');
        _pickups[pickup.id] = view;
        world.add(view);
      }
      view.updateFromState(pickup, force);
    }
    for (final id in _pickups.keys.toList()) {
      if (!state.pickups.containsKey(id) || !state.pickups[id]!.visible) {
        _pickups.remove(id)?.removeFromParent();
      }
    }
  }

  void _followLocal({bool force = false}) {
    final local = session.state.localPlayer;
    if (local == null) return;
    final target = Vector2(local.pos.dx, local.pos.dy);
    if (force) {
      camera.viewfinder.position = target;
    } else {
      camera.viewfinder.position =
          camera.viewfinder.position * .82 + target * .18;
    }
  }
}

class _MapView extends Component {
  _MapView(this.image, this.game);
  final ui.Image image;
  final ArenaGame game;

  @override
  void render(ui.Canvas canvas) {
    // Blit only the part of the baked map the camera can see. Drawing the
    // full 1920x1152 image every frame sampled ~2x the screen and was the
    // largest raster cost on the tablet.
    final full = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final visible = game.camera.visibleWorldRect;
    final src = visible.intersect(full);
    if (src.isEmpty) return;
    // Clip and blit at the origin: a plain drawImage with a clip is the fast
    // path on this PowerVR GPU, while a src-subrect drawImageRect went
    // through a slow shader path.
    canvas.save();
    canvas.clipRect(src);
    canvas.drawImage(image, Offset.zero, ui.Paint());
    canvas.restore();
  }
}

class _PlayerView extends PositionComponent {
  _PlayerView(this.session, this.player, this.sprite, this.bodyFrac, this.isLocal)
    : super(
        position: Vector2(player.pos.dx, player.pos.dy),
        anchor: Anchor.center,
        size: Vector2(64, 64),
        priority: 20,
      );

  final MatchSession session;
  final PlayerState player;
  final Sprite sprite;
  final double bodyFrac;
  final bool isLocal;
  Vector2 _target = Vector2.zero();
  final Vector2 _predicted = Vector2.zero();
  double _targetAngle = 0;

  void updateFromState(PlayerState state, bool force) {
    _target = Vector2(state.pos.dx, state.pos.dy);
    _targetAngle = math.atan2(state.aim.dy, state.aim.dx);
    if (isLocal) {
      // The local player's aim comes from the stick every frame, not from the
      // 15 Hz snapshot. Guests otherwise see their pawn rotate in steps.
      final aim = session.localAim;
      final move = session.localMove;
      if (aim.distance > .12) {
        _targetAngle = math.atan2(aim.dy, aim.dx);
      } else if (move.distance > .12) {
        _targetAngle = math.atan2(move.dy, move.dx);
      }
    }
    if (force) {
      position = _target.clone();
      _predicted.setFrom(_target);
      angle = _targetAngle;
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (isLocal) {
      if (!session.isHost) {
        // Light client prediction: move the local pawn immediately, then
        // blend back to the host position. The host stays authoritative.
        final move = session.localMove;
        if (move.distance > .12) {
          final dir = move / move.distance;
          final nx = _predicted.x + dir.dx * GameSimulation.playerSpeed * dt;
          final ny = _predicted.y + dir.dy * GameSimulation.playerSpeed * dt;
          if (!_predictionBlocked(nx, ny)) {
            _predicted.x = nx;
            _predicted.y = ny;
          }
        }
        final correction = (dt * 16).clamp(0, 1);
        _predicted.x += (_target.x - _predicted.x) * correction;
        _predicted.y += (_target.y - _predicted.y) * correction;
        position.setFrom(_predicted);
      } else {
        position = position + (_target - position) * (dt * 30).clamp(0, 1);
      }
      angle = _targetAngle;
      return;
    }
    position = position + (_target - position) * (dt * 18).clamp(0, 1);
    var delta = _targetAngle - angle;
    while (delta > math.pi) {
      delta -= math.pi * 2;
    }
    while (delta < -math.pi) {
      delta += math.pi * 2;
    }
    angle += delta * (dt * 20).clamp(0, 1);
  }

  bool _predictionBlocked(double x, double y) {
    const radius = 20.0;
    final arena = session.arena;
    if (x < radius ||
        y < radius ||
        x > arena.width - radius ||
        y > arena.height - radius) {
      return true;
    }
    final point = Offset(x, y);
    for (final wall in arena.walls) {
      if (wall.inflate(radius).contains(point)) return true;
    }
    return false;
  }

  @override
  void render(ui.Canvas canvas) {
    final team = player.team == 0
        ? const Color(0xFF5AB9FF)
        : const Color(0xFFFF7468);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.x / 2, size.y / 2 + 12),
        width: 50,
        height: 20,
      ),
      ui.Paint()..color = const Color(0x55000000),
    );
    canvas.drawCircle(
      Offset(size.x / 2, size.y / 2 + 13),
      3.2,
      ui.Paint()..color = team.withValues(alpha: .9),
    );
    if (isLocal) {
      // Cream ring under your own feet. In co-op the four survivors share one
      // silhouette, so a teammate could not tell which pawn is theirs.
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(size.x / 2, size.y / 2 + 8),
          width: 74,
          height: 48,
        ),
        ui.Paint()
          ..color = const Color(0xCCFFF3D8)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
    }
    // Bilinear only: medium (mipmapped) quality on a rotated, downscaled
    // sprite is a slow Skia path and showed up as raster time.
    final paint = ui.Paint()..filterQuality = ui.FilterQuality.low;
    if (player.downed || player.dead) {
      paint.colorFilter = const ColorFilter.mode(
        Color(0xFF6B6B6B),
        BlendMode.modulate,
      );
    }
    canvas.save();
    canvas.translate(size.x / 2, size.y / 2);
    canvas.rotate(angle);
    // Normalise by the visible body: 44 dp of body, not 72 dp of canvas.
    final side = (44 / bodyFrac).clamp(64.0, 128.0);
    canvas.drawImageRect(
      sprite.image,
      sprite.src,
      Rect.fromCenter(center: Offset.zero, width: side, height: side),
      paint,
    );
    if (isLocal && !player.dead && !player.downed) {
      // A short muzzle line makes the facing readable even on a busy floor.
      final cue = ui.Paint()
        ..color = const Color(0xB3FFF3D8)
        ..strokeWidth = 2.2
        ..strokeCap = ui.StrokeCap.round;
      canvas.drawLine(const Offset(27, 0), const Offset(42, 0), cue);
      canvas.drawCircle(const Offset(45, 0), 2.0, cue);
      if (session.localFiring) {
        canvas.drawCircle(
          const Offset(34, 0),
          5.5,
          ui.Paint()..color = const Color(0xCCFFD27A),
        );
      }
    }
    canvas.restore();
    if (player.huggedBy >= 0) {
      canvas.drawCircle(
        Offset(size.x / 2, size.y / 2),
        34,
        ui.Paint()..color = const Color(0x44FF3B3B),
      );
    }
  }
}

/// Draws every zombie sprite and shadow with a handful of drawAtlas calls.
/// One draw per zombie (plus one for its shadow) was the main raster cost once
/// the horde grew; batching keeps a 24 zombie pile inside the frame budget.
class _HordeView extends Component {
  _HordeView(this.game) : super(priority: 10);
  final ArenaGame game;

  static const Rect _shadowRect = Rect.fromLTWH(0, 0, 64, 32);

  @override
  void render(ui.Canvas canvas) {
    final horde = game._zombies;
    final shadow = game._shadowImage;
    if (horde.isEmpty || shadow == null) return;
    final shadows = <ui.RSTransform>[];
    final groups = <ui.Image, _SpriteBatch>{};
    for (final view in horde.values) {
      if (view.zombie.hp <= 0) continue;
      final radius = view.data.radius as double;
      final thickness = (radius * 1.9).clamp(30.0, 88.0);
      final side = (thickness / view.bodyFrac).clamp(44.0, 300.0);
      shadows.add(
        ui.RSTransform.fromComponents(
          rotation: 0,
          scale: (radius * 2.1) / 64.0,
          anchorX: 32,
          anchorY: 16,
          translateX: view.position.x,
          translateY: view.position.y + radius * .55,
        ),
      );
      final src = view.anim.rectFor(
        view.zombie.attackT > 0
            ? view.anim.attackSlot(
                view.zombie.attackT,
                ZombieState.attackAnim,
              )
            : view.anim.walkSlot(view.walkPhase),
      );
      final batch = groups.putIfAbsent(view.anim.image, _SpriteBatch.new);
      // The frames carry the gait; only a light bob and a short forward
      // lunge on attack are added so a pack does not look mechanical.
      final attacking = view.zombie.attackT > 0;
      final attackP = attacking
          ? (1 - view.zombie.attackT / ZombieState.attackAnim).clamp(0.0, 1.0)
          : 0.0;
      final lunge = math.sin(attackP * math.pi) * 4;
      final bob = attacking
          ? 0.0
          : math.sin(view.walkPhase * math.pi / 2) * 1.2;
      final transform = ui.RSTransform.fromComponents(
        rotation: view.angle,
        scale: side / src.width,
        anchorX: src.width / 2,
        anchorY: src.height / 2,
        translateX: view.position.x + math.cos(view.angle) * lunge,
        translateY: view.position.y + math.sin(view.angle) * lunge + bob,
      );
      batch.transforms.add(transform);
      batch.rects.add(src);
      if (view.zombie.hitT > 0) {
        batch.flashTransforms.add(transform);
        batch.flashRects.add(src);
      }
    }
    if (shadows.isNotEmpty) {
      canvas.drawAtlas(
        shadow,
        shadows,
        List<Rect>.filled(shadows.length, _shadowRect),
        null,
        null,
        null,
        ui.Paint()..filterQuality = ui.FilterQuality.low,
      );
    }
    for (final entry in groups.entries) {
      canvas.drawAtlas(
        entry.key,
        entry.value.transforms,
        entry.value.rects,
        null,
        null,
        null,
        ui.Paint()..filterQuality = ui.FilterQuality.none,
      );
      if (entry.value.flashTransforms.isNotEmpty) {
        canvas.drawAtlas(
          entry.key,
          entry.value.flashTransforms,
          entry.value.flashRects,
          null,
          null,
          null,
          ui.Paint()
            ..filterQuality = ui.FilterQuality.low
            ..colorFilter = const ui.ColorFilter.mode(
              Color(0x8CFFFFFF),
              ui.BlendMode.srcIn,
            ),
        );
      }
    }
  }
}

/// Plays the four death frames in place, holds the last pose briefly, then
/// fades out. Purely visual, so it works from a host or a guest snapshot.
class _CorpseView extends PositionComponent {
  _CorpseView(this.anim, Vector2 pos, this.startAngle, this.side, this.radius)
    : super(position: pos, priority: 9);

  static const double fadeDuration = .45;
  final ZombieAnim anim;
  final double startAngle;
  final double side;
  final double radius;
  double t = 0;

  double get _holdEnd {
    final spec = anim.spec;
    if (spec.deathFps <= 0) return .6;
    return spec.death / spec.deathFps + spec.deathHold;
  }

  @override
  void update(double dt) {
    super.update(dt);
    t += dt;
    if (t >= _holdEnd + fadeDuration) removeFromParent();
  }

  @override
  void render(ui.Canvas canvas) {
    final alpha = t <= _holdEnd
        ? 1.0
        : (1 - (t - _holdEnd) / fadeDuration).clamp(0.0, 1.0);
    if (alpha <= 0) return;
    canvas.save();
    canvas.rotate(startAngle);
    if (alpha < 1) {
      canvas.saveLayer(
        Rect.fromCircle(center: Offset.zero, radius: side),
        ui.Paint()
          ..color = Color.fromARGB((alpha * 255).round(), 255, 255, 255),
      );
    }
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(0, radius * .55),
        width: radius * 2.1,
        height: radius * 1.1,
      ),
      ui.Paint()..color = const Color(0x55000000),
    );
    canvas.drawImageRect(
      anim.image,
      anim.rectFor(anim.deathSlot(t)),
      Rect.fromCenter(center: Offset.zero, width: side, height: side),
      ui.Paint()..filterQuality = ui.FilterQuality.low,
    );
    if (alpha < 1) canvas.restore();
    canvas.restore();
  }
}

class _SpriteBatch {
  final List<ui.RSTransform> transforms = [];
  final List<Rect> rects = [];
  final List<ui.RSTransform> flashTransforms = [];
  final List<Rect> flashRects = [];
}

class _ZombieView extends PositionComponent {
  _ZombieView(this.zombie, this.anim, this.bodyFrac, this.data)
    : walkPhase = (zombie.zid * 0.37) % 4,
      super(
        position: Vector2(zombie.pos.dx, zombie.pos.dy),
        anchor: Anchor.center,
        priority: 10,
      );

  final ZombieState zombie;
  final ZombieAnim anim;
  final double bodyFrac;
  final dynamic data;
  /// Advances in animation frames, offset per zombie so a pack does not step
  /// in lockstep.
  double walkPhase;
  Vector2 _target = Vector2.zero();
  double _targetAngle = 0;

  void updateFromState(ZombieState state, bool force) {
    _target = Vector2(state.pos.dx, state.pos.dy);
    _targetAngle = state.rotation;
    if (force) {
      position = _target.clone();
      angle = _targetAngle;
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    position = position + (_target - position) * (dt * 14).clamp(0, 1);
    var delta = _targetAngle - angle;
    while (delta > math.pi) {
      delta -= math.pi * 2;
    }
    while (delta < -math.pi) {
      delta += math.pi * 2;
    }
    angle += delta * (dt * 14).clamp(0, 1);
    if (zombie.attackT <= 0 && anim.spec.walkFps > 0) {
      // Faster types step faster; the phase still follows time, so a zombie
      // pressed against a wall keeps its gait instead of freezing.
      final speed = (data.baseSpeed as num).toDouble();
      final rate = (speed / 60).clamp(.75, 1.6);
      walkPhase += dt * anim.spec.walkFps * rate;
    }
  }

  @override
  void render(ui.Canvas canvas) {
    // Sprite and shadow are batched by _HordeView; this component only adds
    // the damage bar, which appears for a short while after a hit.
    final radius = data.radius as double;
    final hpFrac = (zombie.hp / zombie.maxHp).clamp(0, 1);
    if (hpFrac < .99) {
      final w = radius * 2;
      canvas.drawRect(
        Rect.fromLTWH(-w / 2, -radius - 18, w, 5),
        ui.Paint()..color = const Color(0xCC061E26),
      );
      canvas.drawRect(
        Rect.fromLTWH(-w / 2, -radius - 18, w * hpFrac, 5),
        ui.Paint()..color = const Color(0xFFD94A4A),
      );
    }
  }
}

class _PickupView extends PositionComponent {
  _PickupView(this.session, this.pickup, this.sprite, this.molotov)
    : super(
        position: Vector2(pickup.pos.dx, pickup.pos.dy),
        anchor: Anchor.center,
        priority: 5,
      );

  final MatchSession session;
  final PickupState pickup;
  final Sprite sprite;
  final bool molotov;
  Vector2 _target = Vector2.zero();

  void updateFromState(PickupState state, bool force) {
    _target = Vector2(state.pos.dx, state.pos.dy);
    if (force) position = _target.clone();
  }

  @override
  void update(double dt) {
    super.update(dt);
    position = position + (_target - position) * (dt * 10).clamp(0, 1);
  }

  @override
  void render(ui.Canvas canvas) {
    final local = session.state.localPlayer;
    final inRange =
        pickup.visible &&
        local != null &&
        (local.pos - pickup.pos).distance <= GameSimulation.pickupRange + 10;
    // A ground object, not a HUD slot: shadow, then a soft glow only when the
    // local pawn can actually pick it up.
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 10), width: 40, height: 14),
      ui.Paint()..color = const Color(0x55000000),
    );
    // A faint amber pool under the item. Seven of eight weapon fills are
    // darker than the grass, so the rim alone was too quiet on the floor.
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 4), width: 40, height: 18),
      ui.Paint()..color = const Color(0x33FFC46A),
    );
    if (inRange) {
      // A small marker on the item, not a big ring around the player's feet.
      canvas.drawCircle(
        Offset.zero,
        17,
        ui.Paint()..color = const Color(0x22F2C94C),
      );
      final chevron = ui.Paint()
        ..color = const Color(0xCCFFF3D8)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = ui.StrokeCap.round;
      canvas.drawLine(const Offset(-7, -32), const Offset(0, -40), chevron);
      canvas.drawLine(const Offset(0, -40), const Offset(7, -32), chevron);
    }
    if (pickup.kind == 'supply') {
      final rect = Rect.fromCenter(center: Offset.zero, width: 42, height: 34);
      final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(7));
      canvas.drawRRect(rrect, ui.Paint()..color = const Color(0xFF8B5A2B));
      canvas.drawRRect(
        rrect,
        ui.Paint()
          ..color = inRange ? const Color(0xFFFFD54A) : const Color(0xFF8B6A32)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = inRange ? 3 : 2,
      );
      final cross = ui.Paint()
        ..color = const Color(0xFFFFF8E8)
        ..strokeWidth = 4
        ..strokeCap = ui.StrokeCap.round;
      canvas.drawLine(const Offset(-8, 0), const Offset(8, 0), cross);
      canvas.drawLine(const Offset(0, -8), const Offset(0, 8), cross);
      return;
    }
    final paint = ui.Paint()..filterQuality = ui.FilterQuality.low;
    if (molotov) {
      paint.colorFilter = const ColorFilter.mode(
        Color(0xFFFF8A3D),
        BlendMode.modulate,
      );
    }
    final frame = GameData.instance.weaponFrames[pickup.weaponId];
    final aspect = frame == null ? 2.0 : frame.width / frame.height;
    final height = 19.0;
    final width = (height * aspect).clamp(14.0, 50.0);
    final dst = Rect.fromCenter(center: Offset.zero, width: width, height: height);
    // A thin cream rim around the silhouette. Without it seven of the eight
    // weapons sat at 1.2-2.3:1 against the grass and simply disappeared.
    final rim = ui.Paint()
      ..colorFilter = const ui.ColorFilter.mode(
        Color(0xFFFFE9C4),
        ui.BlendMode.srcIn,
      )
      ..filterQuality = ui.FilterQuality.low;
    for (final offset in const [
      Offset(-2.2, 0),
      Offset(2.2, 0),
      Offset(0, -2.2),
      Offset(0, 2.2),
      Offset(-1.4, -1.4),
      Offset(1.4, 1.4),
    ]) {
      canvas.drawImageRect(sprite.image, sprite.src, dst.shift(offset), rim);
    }
    canvas.drawImageRect(
      sprite.image,
      sprite.src,
      dst,
      paint,
    );
  }
}

class _OverlayView extends Component {
  _OverlayView(this.session);
  final MatchSession session;

  @override
  void render(ui.Canvas canvas) {
    final state = session.state;
    if (state.objectiveType == 'defend' && state.generatorAlive) {
      final p = state.objectivePos;
      canvas.drawCircle(
        p,
        state.objectiveRadius,
        ui.Paint()..color = const Color(0x2235D6B2),
      );
      canvas.drawCircle(
        p,
        state.objectiveRadius,
        ui.Paint()
          ..color = const Color(0xAA35D6B2)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 3,
      );
      canvas.drawCircle(p, 46, ui.Paint()..color = const Color(0xCC0F303A));
      canvas.drawCircle(
        p,
        46,
        ui.Paint()
          ..color = const Color(0xFFF08A4B)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 4,
      );
      final frac = (state.generatorHp / state.generatorMaxHp).clamp(0.0, 1.0);
      const w = 120.0;
      final top = p.dy - state.objectiveRadius - 22;
      canvas.drawRect(
        Rect.fromLTWH(p.dx - w / 2, top, w, 8),
        ui.Paint()..color = const Color(0xCC061E26),
      );
      canvas.drawRect(
        Rect.fromLTWH(p.dx - w / 2, top, w * frac, 8),
        ui.Paint()..color = const Color(0xFF35D6B2),
      );
    }
    if (state.objectiveType == 'reach') {
      final p = state.objectivePos;
      canvas.drawCircle(
        p,
        state.objectiveRadius,
        ui.Paint()..color = const Color(0x2235D6B2),
      );
      canvas.drawCircle(
        p,
        state.objectiveRadius,
        ui.Paint()
          ..color = const Color(0xAA35D6B2)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 4,
      );
      canvas.drawCircle(
        p,
        state.objectiveRadius * .6,
        ui.Paint()
          ..color = const Color(0x66FFF8E8)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    for (final hazard in session.state.hazards.values) {
      final p = Offset(hazard.pos.dx, hazard.pos.dy);
      canvas.drawCircle(
        p,
        hazard.radius,
        ui.Paint()..color = const Color(0x44FF7A3D),
      );
      canvas.drawCircle(
        p,
        hazard.radius,
        ui.Paint()
          ..color = const Color(0xAAFFB067)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
    for (final effect in session.state.effects) {
      final alpha = (effect.ttl * 12).clamp(0, 1).toDouble();
      canvas.drawLine(
        Offset(effect.from.dx, effect.from.dy),
        Offset(effect.to.dx, effect.to.dy),
        ui.Paint()
          ..color = effect.color.withValues(alpha: alpha)
          ..strokeWidth = 3
          ..strokeCap = ui.StrokeCap.round,
      );
    }
  }
}

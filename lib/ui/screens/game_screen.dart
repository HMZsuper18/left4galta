import 'dart:async';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../game/flame/arena_game.dart';
import '../../game/match_session.dart';
import '../../game/match_state.dart';
import '../../models/match_config.dart';
import '../../services/app_lifecycle.dart';
import '../../services/game_data.dart';
import '../../dev_launch.dart';
import '../../services/progress_store.dart';
import '../../services/story_levels.dart';
import '../../services/room_controller.dart';
import '../../services/settings_store.dart';
import '../../theme/app_colors.dart';
import '../widgets/game_button.dart';
import '../widgets/panel_card.dart';
import 'home_screen.dart';
import 'lobby_screen.dart';

class GameScreen extends StatefulWidget {
  const GameScreen({
    super.key,
    required this.config,
    required this.isHost,
    required this.host,
    required this.udpPort,
    required this.localId,
  });

  final MatchConfig config;
  final bool isHost;
  final String host;
  final int udpPort;
  final int localId;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late MatchSession _session;
  late ArenaGame _game;
  RoomController? _controller;
  MatchStartCallback? _startHandler;
  bool _wired = false;
  bool _paused = false;
  bool _saved = false;
  bool _devChosen = false;
  bool _devRetried = false;
  bool _devWon = false;
  bool _devNexted = false;
  bool _devPendingSet = false;
  bool _connectionLost = false;
  bool _autoPaused = false;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    final controller = context.read<RoomController>();
    _session = MatchSession(
      config: widget.config,
      isHost: widget.isHost,
      peerToken: controller.matchToken,
      hostTokens: controller.matchPeerTokens,
      host: widget.host,
      udpPort: widget.udpPort,
      localId: widget.localId,
    );
    _session.addListener(_onSessionChanged);
    _game = ArenaGame(_session);
    _session.start();
    AppLifecycle.inBackground.addListener(_onBackgroundChanged);
  }

  void _onBackgroundChanged() {
    if (!mounted) return;
    if (AppLifecycle.inBackground.value) {
      // Guests follow the host; pausing here would only hide their own screen.
      if (!widget.isHost) return;
      if (!_paused) {
        _autoPaused = true;
        _openPause();
      }
    } else if (_autoPaused) {
      _autoPaused = false;
      if (_paused) _resume();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_wired) return;
    _wired = true;
    _controller = context.read<RoomController>();
    _controller!.onReturnToLobby = _onReturnToLobby;
    _controller!.onRestart = _restartSession;
    _startHandler = (config, {required isHost, required host, required udpPort}) {
      _startConfig(config, isHost: isHost, host: host, udpPort: udpPort);
    };
    _controller!.setMatchStartHandler(_startHandler);
  }

  @override
  void dispose() {
    AppLifecycle.inBackground.removeListener(_onBackgroundChanged);
    WakelockPlus.disable();
    _session.removeListener(_onSessionChanged);
    if (_controller?.onReturnToLobby == _onReturnToLobby) {
      _controller?.onReturnToLobby = null;
    }
    if (_controller?.onRestart == _restartSession) {
      _controller?.onRestart = null;
    }
    final handler = _startHandler;
    if (handler != null) _controller?.clearMatchStartHandler(handler);
    _session.dispose();
    super.dispose();
  }

  void _onSessionChanged() {
    if (!mounted) return;
    final state = _session.state;
    // The host vanished: show the error and take a guest back to the lobby
    // instead of leaving it on a frozen frame.
    if (_session.error != null && !_connectionLost) {
      _connectionLost = true;
      if (!widget.isHost) {
        Future<void>.delayed(const Duration(milliseconds: 1400), () {
          if (mounted) _onReturnToLobby();
        });
      }
    }
    if (state.levelComplete && !_saved) {
      final progress = context.read<ProgressStore>();
      final mode = _session.config.mode;
      final level = _session.config.level;
      if (widget.isHost || progress.isUnlocked(mode, level)) {
        _saved = true;
        progress.complete(mode, level);
      }
    }
    if (!widget.isHost) return;

    if (DevRuntime.autoWin && !_devWon && !state.ended) {
      _devWon = true;
      Future<void>.delayed(const Duration(seconds: 2), () {
        DevRuntime.autoWin = false;
        if (mounted && !_session.state.ended) _session.debugFinishLevel();
      });
    }
    if (state.levelComplete && DevRuntime.autoNext && !_devNexted) {
      _devNexted = true;
      Future<void>.delayed(const Duration(seconds: 1), () {
        DevRuntime.autoNext = false;
        if (mounted) _nextLevel();
      });
    }
    if (state.levelFailed && DevRuntime.autoRetry && !_devRetried) {
      _devRetried = true;
      Future<void>.delayed(const Duration(seconds: 1), () {
        DevRuntime.autoRetry = false;
        DevRuntime.escapeChoice = null;
        if (mounted) _restartSession();
      });
    }
    if (DevRuntime.escapeChoice != null && state.levelIndex == 50 && !state.escapeChoicePending && !state.ended && !_devPendingSet) {
      _devPendingSet = true;
      Future<void>.delayed(const Duration(seconds: 1), () {
        if (mounted && !_session.state.ended) _session.debugEscapePending();
      });
    }
    if (state.escapeChoicePending && (DevRuntime.escapeChoice == 'left' || DevRuntime.escapeChoice == 'right') && !_devChosen) {
      _devChosen = true;
      Future<void>.delayed(const Duration(milliseconds: 600), () {
        if (mounted) _session.chooseEscape(DevRuntime.escapeChoice!);
      });
    }
  }

  Future<void> _startConfig(MatchConfig config, {required bool isHost, required String host, required int udpPort}) async {
    if (!mounted) return;
    final old = _session;
    old.removeListener(_onSessionChanged);
    await old.stop();
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (!mounted) {
      old.dispose();
      return;
    }
    final session = MatchSession(
      config: config,
      isHost: isHost,
      peerToken: _controller?.matchToken,
      hostTokens: _controller?.matchPeerTokens ?? const {},
      host: host,
      udpPort: udpPort,
      localId: widget.localId,
    );
    final game = ArenaGame(session);
    session.addListener(_onSessionChanged);
    session.start();
    old.dispose();
    setState(() {
      _session = session;
      _game = game;
      _paused = false;
      _saved = false;
      _devChosen = false;
      _devRetried = false;
      _devWon = false;
      _devNexted = false;
      _devPendingSet = false;
      _connectionLost = false;
    });
  }

  void _restartSession() {
    _startConfig(_session.config, isHost: widget.isHost, host: _session.host, udpPort: _session.udpPort);
  }

  void _nextLevel() {
    if (!widget.isHost) return;
    final current = _session.config;
    final next = current.level + 1;
    if (next > StoryLevels.maxLevel) return;
    final level = StoryLevels.byIndex(current.mode, next);
    final config = current.copyWith(level: next, seed: level?.seed ?? current.seed + 1);
    _controller?.startLevel(config);
  }

  void _chooseEscape(String side) {
    _session.chooseEscape(side);
  }

  void _onReturnToLobby() {
    if (!mounted) return;
    _session.stop();
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const LobbyScreen()));
  }

  void _openPause() {
    if (_paused) return;
    setState(() => _paused = true);
    _session.setPaused(true);
  }

  void _resume() {
    if (!_paused) return;
    setState(() => _paused = false);
    _session.setPaused(false);
  }

  Future<void> _leaveToMenu() async {
    _session.stop();
    await _controller?.leave();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (_) => false,
    );
  }

  void _returnToLobby() {
    if (widget.isHost) {
      _session.stop();
      _controller?.hostReturnToLobby();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('المضيف هو اللي يرجعكم للغرفة')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _openPause();
      },
      child: Scaffold(
        backgroundColor: AppColors.tealDark,
        body: AnimatedBuilder(
          animation: _session,
          builder: (context, _) {
            final state = _session.state;
            return Stack(
              fit: StackFit.expand,
              children: [
                GameWidget(game: _game),
                if ((state.localPlayer?.gasT ?? 0) > 0)
                  IgnorePointer(child: Container(color: const Color(0x334C7A12))),
                _Hud(session: _session, onPause: _openPause),
                if (_session.error != null)
                  _ErrorOverlay(message: _session.error!)
                else if ((_controller?.error ?? '').isNotEmpty && !state.ended)
                  _ErrorOverlay(message: _controller!.error!),
                if (!_paused && !state.ended && !state.escapeChoicePending && _session.error == null && !state.hostPaused)
                  _Controls(session: _session),
                if (!widget.isHost && state.hostPaused && !state.ended) const _HostPausedBanner(),
                if (state.hasBoss)
                  Positioned(
                    bottom: 36,
                    left: 0,
                    right: 0,
                    child: Center(child: _BossBar(state: state)),
                  ),
                if (state.escapeChoicePending && !state.ended)
                  _EscapeChoiceOverlay(isHost: widget.isHost, onChoose: _chooseEscape),
                if (_paused) _PauseOverlay(
                  isHost: widget.isHost,
                  onResume: _resume,
                  onLobby: _returnToLobby,
                  onMenu: _leaveToMenu,
                ),
                if (state.ended) _ResultsOverlay(
                  session: _session,
                  isHost: widget.isHost,
                  onLobby: _returnToLobby,
                  onMenu: _leaveToMenu,
                  onRetry: () {
                    if (_controller != null) {
                      _controller!.restartMatch();
                    } else {
                      _restartSession();
                    }
                  },
                  onNext: _nextLevel,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Hud extends StatelessWidget {
  const _Hud({required this.session, required this.onPause});

  final MatchSession session;
  final VoidCallback onPause;

  @override
  Widget build(BuildContext context) {
    final state = session.state;
    final local = state.localPlayer;
    final weapon = local == null ? null : GameData.instance.weapons[local.gunId];
    final role = session.localRole;
    return SafeArea(
      child: IgnorePointer(
        ignoring: false,
        child: Stack(
          children: [
            Positioned(
              top: 10,
              left: 10,
              right: 10,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // 616 dp is a phone in landscape: cards flex, the level card
                  // keeps priority, and the team card folds away when there is
                  // no room for a third column.
                  final width = constraints.maxWidth;
                  final tight = width < 520;
                  final scaler = MediaQuery.textScalerOf(context);
                  final scale = (scaler.scale(10) / 10).clamp(1.0, 1.2);
                  return MediaQuery(
                    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!tight) ...[
                          Flexible(
                            flex: 3,
                            child: _hudCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.groups_rounded, color: AppColors.mint, size: 16),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          role == 'mover' ? 'الفريق • تحريك' : role == 'gunner' ? 'الفريق • تصويب' : 'الفريق',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 13, color: AppColors.orange),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    state.teamText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w600, fontSize: 12, color: AppColors.cream),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          flex: 5,
                          child: _hudCard(
                            child: Column(
                              children: [
                                SizedBox(
                                  width: double.infinity,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      state.isPvp
                                          ? '\u2066${state.scoreText}\u2069'
                                          : state.isStoryLevel
                                              ? 'المرحلة ${state.levelIndex}'
                                              : 'قصة تعاونية • الموجة ${state.wave}',
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      softWrap: false,
                                      style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 18, color: AppColors.yellow),
                                    ),
                                  ),
                                ),
                                Text(
                                  state.isPvp
                                      ? 'فريق أ ضد فريق ب'
                                      : state.isStoryLevel
                                          ? state.objectiveHudText
                                          : '${state.zombies.length} زومبي',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: AppColors.mutedOnCard),
                                ),
                                if (state.isStoryLevel && state.objectiveTarget > 0 && state.objectiveType != 'boss' && state.objectiveType != 'escape')
                                  Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(3),
                                      child: LinearProgressIndicator(
                                        value: (state.objectiveProgress / state.objectiveTarget).clamp(0.0, 1.0).toDouble(),
                                        minHeight: 4,
                                        backgroundColor: AppColors.tealDark,
                                        valueColor: const AlwaysStoppedAnimation(AppColors.mint),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          flex: 4,
                          child: _hudCard(
                            child: Row(
                              children: [
                                _weaponIcon(local),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        weapon?.nameAr ?? (local?.molotov == true ? 'مولوتوف' : 'سكين'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800, fontSize: 13, color: AppColors.cream),
                                      ),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: ClipRRect(
                                              borderRadius: BorderRadius.circular(8),
                                              child: LinearProgressIndicator(
                                                value: ((local?.hp ?? 0) / (local?.maxHp ?? 100)).clamp(0, 1),
                                                minHeight: 8,
                                                backgroundColor: AppColors.tealDark,
                                                valueColor: AlwaysStoppedAnimation((local?.hp ?? 0) <= 25 ? AppColors.red : AppColors.green),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Text('${(local?.hp ?? 0).round()}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: AppColors.mutedOnCard)),
                                        ],
                                      ),
                                      Row(
                                        children: [
                                          Text(
                                            weapon != null ? 'رصاص' : 'عدد',
                                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: AppColors.mutedOnCard),
                                          ),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: AlignmentDirectional.centerStart,
                                              child: Text(
                                                weapon != null ? '\u2066${local?.ammo ?? 0} / ${local?.spare ?? 0}\u2069' : (local?.molotov == true ? '١' : '∞'),
                                                maxLines: 1,
                                                style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 13, color: (local?.ammo ?? 0) == 0 ? AppColors.dangerText : AppColors.yellow),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        _roundButton(
                          icon: Icons.pause_rounded,
                          onTap: onPause,
                          size: 44,
                          color: AppColors.teal,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            if ((local?.downed ?? false) || (local?.dead ?? false) || (local?.huggedBy ?? -1) >= 0 || (local?.reviveProgress ?? 0) > 0)
              Positioned(
                top: 104,
                left: 0,
                right: 0,
                child: Text(
                  local!.dead
                      ? 'مت • العودة بعد ${local.deadT.ceil()}'
                      : local.downed
                          ? 'ساقط • ${local.downedT.ceil()}'
                          : local.huggedBy >= 0
                              ? 'ممسوك! اقتل الحاضن'
                              : 'بنسعف... ${((local.reviveProgress / 3) * 100).round()}%',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 20, color: AppColors.yellow),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _hudCard({required Widget child, double? width}) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xCC061E26),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border, width: 2),
        boxShadow: const [BoxShadow(color: AppColors.shadow, offset: Offset(0, 4), blurRadius: 8)],
      ),
      child: child,
    );
  }

  Widget _roundButton({required IconData icon, required VoidCallback onTap, required double size, required Color color}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: .9),
          border: Border.all(color: AppColors.border, width: 3),
          boxShadow: const [BoxShadow(color: AppColors.shadow, offset: Offset(0, 4), blurRadius: 8)],
        ),
        child: Icon(icon, color: AppColors.cream, size: size * .55),
      ),
    );
  }

  Widget _weaponIcon(PlayerState? local) {
    if (local == null) return const SizedBox(width: 42, height: 42);
    if (local.gunId.isEmpty) {
      return Image.asset(
        'assets/sprites/weapons/weapon_silencer.png',
        width: 42,
        height: 42,
        color: AppColors.mutedOnCard,
        colorBlendMode: BlendMode.modulate,
      );
    }
    final weapon = GameData.instance.weapons[local.gunId];
    if (weapon == null) return const SizedBox(width: 42, height: 42);
    return Image.asset(
      'assets/sprites/weapons/${weapon.texture}',
      width: 42,
      height: 42,
      color: weapon.tint,
      colorBlendMode: BlendMode.modulate,
    );
  }
}

class _Controls extends StatefulWidget {
  const _Controls({required this.session});

  final MatchSession session;

  @override
  State<_Controls> createState() => _ControlsState();
}

class _StickTouch {
  _StickTouch(this.pointer, this.origin, this.left);
  final int pointer;
  final Offset origin;
  final bool left;
  Offset current = Offset.zero;
}

class _ControlsState extends State<_Controls> {
  static const double _inputRadius = 54;
  static const double _visual = 120;
  static const double _travel = 34;

  final Map<int, _StickTouch> _touches = {};
  Timer? _hintTimer;
  bool _hint = true;
  bool _firing = false;
  Timer? _fireTimer;

  @override
  void initState() {
    super.initState();
    _hintTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _hint = false);
    });
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    _fireTimer?.cancel();
    widget.session.setShootHeld(false);
    widget.session.setMove(Offset.zero);
    widget.session.setAim(Offset.zero);
    super.dispose();
  }

  void _sync() {
    final settings = context.read<SettingsStore>();
    final role = widget.session.localRole;
    var move = Offset.zero;
    var aim = Offset.zero;
    for (final touch in _touches.values) {
      var v = touch.current / _inputRadius;
      if (v.distance > 1) v = v / v.distance;
      if (v.distance < .12) v = Offset.zero;
      if (touch.left) {
        move = v;
      } else {
        aim = v;
      }
    }
    if (role == 'full' || role == 'mover') widget.session.setMove(move);
    if (role == 'full' || role == 'gunner') {
      widget.session.setAim(aim * settings.aimSensitivity);
      final p = widget.session.state.localPlayer;
      final firing = settings.autoFire &&
          aim.distance > .55 &&
          p != null &&
          !p.dead &&
          !p.downed &&
          p.ammo > 0;
      if (firing != _firing) {
        _firing = firing;
        _fireTimer?.cancel();
        _fireTimer = null;
        if (firing) {
          // setShootHeld marks one trigger press. Semi-automatic weapons need
          // a fresh press per shot, so keep pulsing below the weapon cadence.
          widget.session.setShootHeld(true);
          _fireTimer = Timer.periodic(const Duration(milliseconds: 90), (_) {
            if (!_firing) return;
            final live = widget.session.state.localPlayer;
            if (live != null && live.ammo > 0 && !live.dead && !live.downed) {
              widget.session.setShootHeld(true);
            }
          });
        } else {
          widget.session.setShootHeld(false);
        }
      }
    }
  }

  void _down(PointerDownEvent e, Size size) {
    if (_touches.length >= 2) return;
    final role = widget.session.localRole;
    final left = e.localPosition.dx < size.width / 2;
    final allowed = left ? (role == 'full' || role == 'mover') : (role == 'full' || role == 'gunner');
    if (!allowed) return;
    if (_touches.values.any((t) => t.left == left)) return;
    setState(() => _touches[e.pointer] = _StickTouch(e.pointer, e.position, left));
    _sync();
  }

  void _move(PointerMoveEvent e) {
    final touch = _touches[e.pointer];
    if (touch == null) return;
    var delta = e.position - touch.origin;
    if (delta.distance > _inputRadius) delta = delta / delta.distance * _inputRadius;
    touch.current = delta;
    setState(() {});
    _sync();
  }

  void _up(PointerEvent e) {
    if (_touches.remove(e.pointer) == null) return;
    setState(() {});
    _sync();
  }

  Widget _stick(_StickTouch touch, SettingsStore settings) {
    final value = touch.current.distance > _inputRadius
        ? touch.current / touch.current.distance
        : touch.current / _inputRadius;
    final alpha = (settings.joystickOpacity * .55).clamp(.12, .6);
    final color = touch.left ? AppColors.mint : AppColors.yellow;
    final knob = _visual * .38;
    return Positioned(
      left: touch.origin.dx - _visual / 2,
      top: touch.origin.dy - _visual / 2,
      child: IgnorePointer(
        child: SizedBox(
          width: _visual,
          height: _visual,
          child: Stack(
            children: [
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.tealDark.withValues(alpha: alpha * .55),
                  border: Border.all(color: color.withValues(alpha: alpha), width: 2),
                ),
              ),
              Positioned(
                left: (_visual - knob) / 2 + value.dx * _travel,
                top: (_visual - knob) / 2 + value.dy * _travel,
                child: Container(
                  width: knob,
                  height: knob,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withValues(alpha: (alpha + .25).clamp(.3, .85)),
                    border: Border.all(color: AppColors.cream.withValues(alpha: .5), width: 2),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsStore>();
    final role = widget.session.localRole;
    final hasMove = role == 'full' || role == 'mover';
    final hasAim = role == 'full' || role == 'gunner';
    return LayoutBuilder(builder: (context, constraints) {
      final size = Size(constraints.maxWidth, constraints.maxHeight);
      final topInset = MediaQuery.paddingOf(context).top + 96;
      return Stack(
        children: [
          Positioned.fill(
            top: topInset,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => _down(e, size),
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: const SizedBox.expand(),
            ),
          ),
          for (final touch in _touches.values) _stick(touch, settings),
          if (hasMove)
            Positioned(
              left: 18,
              bottom: 150,
              child: _ActionButton(
                radius: 30,
                color: const Color(0xFFA56BE0),
                icon: Icons.touch_app_rounded,
                label: 'تفاعل',
                onDown: () => widget.session.setInteractHeld(true),
                onUp: () => widget.session.setInteractHeld(false),
              ),
            ),
          if (hasAim)
            Positioned(
              right: 18,
              bottom: 20,
              child: _ActionButton(
                radius: 26,
                color: AppColors.blue,
                icon: Icons.replay_rounded,
                label: 'تعبئة',
                onDown: widget.session.pressReload,
                onUp: () {},
              ),
            ),
          if (_hint)
            Positioned(
              left: 0,
              right: 0,
              bottom: 12,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xAA061E26),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'اسحب في أي مكان للتحرك • النصف الأيمن يصوّب ويطلق',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: AppColors.cream),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    });
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.radius,
    required this.color,
    required this.icon,
    required this.label,
    required this.onDown,
    required this.onUp,
  });

  final double radius;
  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onDown;
  final VoidCallback onUp;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => onDown(),
      onTapUp: (_) => onUp(),
      onTapCancel: onUp,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: radius * 2,
            height: radius * 2,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: .88),
              border: Border.all(color: AppColors.border, width: 4),
              boxShadow: const [BoxShadow(color: AppColors.shadow, offset: Offset(0, 4), blurRadius: 8)],
            ),
            child: Icon(icon, color: AppColors.cream, size: radius * .72),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800, fontSize: 11, color: AppColors.cream),
          ),
        ],
      ),
    );
  }
}

class _PauseOverlay extends StatelessWidget {
  const _PauseOverlay({required this.isHost, required this.onResume, required this.onLobby, required this.onMenu});

  final bool isHost;
  final VoidCallback onResume;
  final VoidCallback onLobby;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    return _Modal(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('وقفة', textAlign: TextAlign.center, style: Theme.of(context).textTheme.displayMedium?.copyWith(fontSize: 50)),
          ),
          const SizedBox(height: 4),
          const Text('خذ نفس، الزومبي بيستنوك.', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Cairo', color: AppColors.mutedOnCard)),
          const SizedBox(height: 14),
          GameButton(label: 'استئناف', icon: Icons.play_arrow_rounded, onPressed: onResume),
          const SizedBox(height: 8),
          if (isHost)
            GameButton(label: 'خروج للغرفة', icon: Icons.groups_rounded, style: GameButtonStyle.ghost, onPressed: onLobby),
          if (isHost) const SizedBox(height: 8),
          GameButton(label: 'خروج للقائمة', icon: Icons.logout_rounded, style: GameButtonStyle.danger, onPressed: onMenu),
        ],
      ),
    );
  }
}

class _ResultsOverlay extends StatelessWidget {
  const _ResultsOverlay({
    required this.session,
    required this.isHost,
    required this.onLobby,
    required this.onMenu,
    required this.onRetry,
    required this.onNext,
  });

  final MatchSession session;
  final bool isHost;
  final VoidCallback onLobby;
  final VoidCallback onMenu;
  final VoidCallback onRetry;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final state = session.state;
    final story = state.isStoryLevel;
    final success = state.levelComplete;
    final failure = state.levelFailed;
    final title = failure
        ? 'انتهت المحاولة'
        : success
            ? (state.levelIndex == StoryLevels.maxLevel ? 'النهاية' : 'خلصت المرحلة')
            : 'انتهت المباراة';
    return _Modal(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.mint),
          ),
          const SizedBox(height: 4),
          Text(
            state.resultText.isEmpty ? 'انتهت' : state.resultText,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.displayMedium?.copyWith(
                  fontSize: state.resultText.length > 18 ? 28 : 44,
                  color: AppColors.yellow,
                ),
          ),
          if (state.scoreLine.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              state.scoreLine,
              textAlign: TextAlign.center,
              style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700, fontSize: 16, color: AppColors.cream),
            ),
          ],
          const SizedBox(height: 16),
          if (story && isHost && success && state.levelIndex < StoryLevels.maxLevel) ...[
            GameButton(label: 'المرحلة التالية', icon: Icons.skip_next_rounded, onPressed: onNext),
            const SizedBox(height: 8),
          ],
          if (story && isHost && failure) ...[
            GameButton(
              label: 'إعادة المحاولة',
              icon: Icons.refresh_rounded,
              style: GameButtonStyle.secondary,
              onPressed: onRetry,
            ),
            const SizedBox(height: 8),
          ],
          if (story && !isHost && (success || failure))
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text(
                'بانتظار المضيف...',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'Cairo', color: AppColors.mutedOnCard),
              ),
            ),
          if (isHost) ...[
            GameButton(label: 'الغرفة', icon: Icons.groups_rounded, onPressed: onLobby),
            const SizedBox(height: 8),
          ],
          GameButton(label: 'القائمة', icon: Icons.home_rounded, style: GameButtonStyle.ghost, onPressed: onMenu),
        ],
      ),
    );
  }
}

class _BossBar extends StatelessWidget {
  const _BossBar({required this.state});

  final MatchState state;

  @override
  Widget build(BuildContext context) {
    final frac = (state.bossHp / state.bossMaxHp).clamp(0.0, 1.0).toDouble();
    return Container(
      width: 460,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xCC061E26),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.orange, width: 2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'بوستر امبوستر',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 14, color: AppColors.yellow),
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: frac,
              minHeight: 8,
              backgroundColor: AppColors.tealDark,
              valueColor: const AlwaysStoppedAnimation(AppColors.red),
            ),
          ),
        ],
      ),
    );
  }
}

class _EscapeChoiceOverlay extends StatelessWidget {
  const _EscapeChoiceOverlay({required this.isHost, required this.onChoose});

  final bool isHost;
  final ValueChanged<String> onChoose;

  @override
  Widget build(BuildContext context) {
    return _Modal(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('الهروب', textAlign: TextAlign.center, style: Theme.of(context).textTheme.displayMedium?.copyWith(fontSize: 44)),
          const SizedBox(height: 6),
          const Text(
            'قدامك طريقين. اختار طريقك.',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'Cairo', color: AppColors.mutedOnCard),
          ),
          const SizedBox(height: 16),
          if (isHost) ...[
            GameButton(
              label: 'الطريق الأيسر — حراس',
              icon: Icons.warning_rounded,
              style: GameButtonStyle.danger,
              onPressed: () => onChoose('left'),
            ),
            const SizedBox(height: 8),
            GameButton(
              label: 'الطريق الأيمن — بوستر امبوستر',
              icon: Icons.local_fire_department_rounded,
              onPressed: () => onChoose('right'),
            ),
          ] else
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'المضيف بيختار الطريق...',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'Cairo', color: AppColors.cream, fontSize: 16),
              ),
            ),
        ],
      ),
    );
  }
}

class _ErrorOverlay extends StatelessWidget {
  const _ErrorOverlay({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return _Modal(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.wifi_off_rounded, color: AppColors.dangerText, size: 48),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'Cairo', color: AppColors.cream, fontSize: 18)),
        ],
      ),
    );
  }
}

class _Modal extends StatelessWidget {
  const _Modal({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xCC061E26),
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          // Large system text must scroll inside the modal, not overflow it.
          maxHeight: MediaQuery.sizeOf(context).height - 24,
        ),
        child: SingleChildScrollView(
          child: PanelCard(
            padding: EdgeInsets.all(MediaQuery.sizeOf(context).height < 420 ? 14 : 20),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Shown to guests when the host backgrounds or pauses the match.
class _HostPausedBanner extends StatelessWidget {
  const _HostPausedBanner();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.hudScrim,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border, width: 2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.pause_circle_filled_rounded, color: AppColors.yellow, size: 28),
            SizedBox(width: 10),
            Text(
              'المضيف في وضع الإيقاف',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 18, color: AppColors.cream),
            ),
          ],
        ),
      ),
    );
  }
}

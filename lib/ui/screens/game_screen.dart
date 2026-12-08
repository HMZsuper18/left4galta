import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../game/flame/arena_game.dart';
import '../../game/match_session.dart';
import '../../game/match_state.dart';
import '../../models/match_config.dart';
import '../../models/weapon_data.dart';
import '../../services/app_lifecycle.dart';
import '../../services/game_data.dart';
import '../../dev_launch.dart';
import '../../services/progress_store.dart';
import '../../services/story_levels.dart';
import '../../services/room_controller.dart';
import '../../services/settings_store.dart';
import '../../theme/app_colors.dart';
import '../widgets/game_button.dart';
import '../widgets/game_glyph.dart';
import '../widgets/panel_card.dart';
import '../widgets/weapon_icon.dart';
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
  bool _leaving = false;
  final ValueNotifier<bool> _controlsVisible = ValueNotifier(true);
  final ValueNotifier<int> _hudTick = ValueNotifier(0);
  Timer? _hudTimer;
  String _uiSignature = '';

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
    _hudTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted) return;
      if (!_paused && !_session.state.ended) _hudTick.value++;
    });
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
    _startHandler =
        (config, {required isHost, required host, required udpPort}) {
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
    _controlsVisible.dispose();
    _hudTimer?.cancel();
    _hudTick.dispose();
    super.dispose();
  }

  void _onSessionChanged() {
    if (!mounted) return;
    final state = _session.state;
    _updateControlsVisible();
    _syncUiState();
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
    if (DevRuntime.escapeChoice != null &&
        state.levelIndex == 50 &&
        !state.escapeChoicePending &&
        !state.ended &&
        !_devPendingSet) {
      _devPendingSet = true;
      Future<void>.delayed(const Duration(seconds: 1), () {
        if (mounted && !_session.state.ended) _session.debugEscapePending();
      });
    }
    if (state.escapeChoicePending &&
        (DevRuntime.escapeChoice == 'left' ||
            DevRuntime.escapeChoice == 'right') &&
        !_devChosen) {
      _devChosen = true;
      Future<void>.delayed(const Duration(milliseconds: 600), () {
        if (mounted) _session.chooseEscape(DevRuntime.escapeChoice!);
      });
    }
  }

  void _syncUiState() {
    final state = _session.state;
    final signature = [
      state.ended,
      state.escapeChoicePending,
      state.hostPaused,
      state.hasBoss,
      (state.localPlayer?.gasT ?? 0) > 0,
      _session.error ?? '',
      _controller?.error ?? '',
      _paused,
    ].join('|');
    if (signature == _uiSignature) return;
    _uiSignature = signature;
    if (mounted) setState(() {});
  }

  void _updateControlsVisible() {
    final state = _session.state;
    final visible =
        !_paused &&
        !state.ended &&
        !state.escapeChoicePending &&
        _session.error == null &&
        !state.hostPaused;
    if (_controlsVisible.value != visible) _controlsVisible.value = visible;
  }

  Future<void> _startConfig(
    MatchConfig config, {
    required bool isHost,
    required String host,
    required int udpPort,
  }) async {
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
    _updateControlsVisible();
    _syncUiState();
  }

  void _restartSession() {
    _startConfig(
      _session.config,
      isHost: widget.isHost,
      host: _session.host,
      udpPort: _session.udpPort,
    );
  }

  void _nextLevel() {
    if (!widget.isHost) return;
    final current = _session.config;
    final next = current.level + 1;
    if (next > StoryLevels.maxLevel) return;
    final level = StoryLevels.byIndex(current.mode, next);
    final config = current.copyWith(
      level: next,
      seed: level?.seed ?? current.seed + 1,
    );
    _controller?.startLevel(config);
  }

  void _chooseEscape(String side) {
    _session.chooseEscape(side);
  }

  void _onReturnToLobby() {
    if (!mounted || _leaving) return;
    _leaving = true;
    unawaited(_session.stop());
    Navigator.of(
      context,
    ).pushReplacement(MaterialPageRoute(builder: (_) => const LobbyScreen()));
  }

  void _openPause() {
    if (_paused) return;
    setState(() => _paused = true);
    _session.setPaused(true);
    _updateControlsVisible();
  }

  void _resume() {
    if (!_paused) return;
    setState(() => _paused = false);
    _session.setPaused(false);
    _updateControlsVisible();
  }

  void _leaveToMenu() {
    if (!mounted || _leaving) return;
    _leaving = true;
    final controller = _controller;
    // Tear the match down after the route changes. Waiting for socket closes
    // here made the pause button feel unresponsive for seconds.
    unawaited(_session.stop());
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (_) => false,
    );
    if (controller != null) unawaited(controller.leave());
  }

  void _returnToLobby() {
    if (widget.isHost) {
      unawaited(_session.stop());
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
        body: Builder(
          builder: (context) {
            final state = _session.state;
            return Stack(
              fit: StackFit.expand,
              children: [
                // Keep the game, the stick layer and the HUD in separate
                // layers: the game repaints every frame, the overlay does not,
                // so without this the whole HUD is rasterised 60 times a
                // second on the tablet's weak GPU.
                RepaintBoundary(child: GameWidget(game: _game)),
                RepaintBoundary(
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _controlsVisible,
                    builder: (context, visible, _) => visible
                        ? _Controls(session: _session)
                        : const SizedBox.shrink(),
                  ),
                ),
                RepaintBoundary(
                  child: ValueListenableBuilder<int>(
                    valueListenable: _hudTick,
                    builder: (context, _, _) {
                      final live = _session.state;
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          if ((live.localPlayer?.gasT ?? 0) > 0)
                            IgnorePointer(
                              child: Container(color: const Color(0x334C7A12)),
                            ),
                          _Hud(session: _session, onPause: _openPause),
                          if (live.hasBoss)
                            Positioned(
                              bottom: 58,
                              left: 0,
                              right: 0,
                              child: Center(child: _BossBar(state: live)),
                            ),
                        ],
                      );
                    },
                  ),
                ),
                if (_session.error != null)
                  _ErrorOverlay(message: _session.error!)
                else if ((_controller?.error ?? '').isNotEmpty && !state.ended)
                  _ErrorOverlay(message: _controller!.error!),
                if (!widget.isHost && state.hostPaused && !state.ended)
                  const _HostPausedBanner(),
                if (state.escapeChoicePending && !state.ended)
                  _EscapeChoiceOverlay(
                    isHost: widget.isHost,
                    onChoose: _chooseEscape,
                  ),
                if (_paused)
                  _PauseOverlay(
                    isHost: widget.isHost,
                    onResume: _resume,
                    onLobby: _returnToLobby,
                    onMenu: _leaveToMenu,
                  ),
                if (state.ended)
                  _ResultsOverlay(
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
    final weapon = local == null
        ? null
        : GameData.instance.weapons[local.gunId];
    final reloadTime = weapon?.reloadTime ?? 0;
    final reloadT = local?.reloadT ?? 0;
    final reloading = reloadT > 0 && reloadTime > 0;
    final reloadFrac =
        reloading ? (1 - reloadT / reloadTime).clamp(0.0, 1.0) : 0.0;
    final players = state.players.values.toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxHeight < 420;
            return Stack(
              children: [
                if (players.length > 1)
                  Positioned(
                    left: 0,
                    top: 2,
                    child: _TeamBars(state: state, players: players),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 1,
                  child: Center(child: _ObjectiveChip(state: state)),
                ),
                Positioned(
                  right: 0,
                  top: 0,
                  child: _ActionButton(
                    radius: compact ? 24 : 26,
                    onDown: onPause,
                    onUp: () {},
                    child: GameGlyph(
                      GameGlyphType.pause,
                      size: compact ? 26 : 30,
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: compact ? 6 : 10,
                  child: Center(
                    child: _Vitals(local: local, weapon: weapon),
                  ),
                ),
                if (reloading)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: compact ? 43 : 49,
                    child: Center(child: _ReloadBar(progress: reloadFrac)),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ObjectiveChip extends StatelessWidget {
  const _ObjectiveChip({required this.state});

  final MatchState state;

  @override
  Widget build(BuildContext context) {
    final label = switch (state.objectiveType) {
      'kill' => 'قتل',
      'collect' => 'جمع',
      'survive' => 'موجات',
      'reach' => 'المخرج',
      'defend' => 'المولد',
      'escape' => 'هروب',
      _ => state.isStoryLevel ? 'المرحلة ${state.levelIndex}' : 'مباراة',
    };
    final progress = state.objectiveTarget > 0
        ? '${state.objectiveProgress}/${state.objectiveTarget}'
        : '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.hudScrim,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.hairline, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const GameGlyph(
            GameGlyphType.target,
            size: 16,
            color: AppColors.orange,
            strokeWidth: 2.0,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w900,
              fontSize: 12,
              color: AppColors.cream,
            ),
          ),
          if (progress.isNotEmpty) ...[
            const SizedBox(width: 7),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                progress,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                  color: AppColors.mutedOnCard,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReloadBar extends StatelessWidget {
  const _ReloadBar({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 96,
      height: 4,
      decoration: BoxDecoration(
        color: const Color(0xAA070A0D),
        borderRadius: BorderRadius.circular(2),
        border: Border.all(color: AppColors.hairline, width: .6),
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: progress.clamp(0.0, 1.0),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.orange,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }
}

class _Vitals extends StatelessWidget {
  const _Vitals({required this.local, required this.weapon});

  final PlayerState? local;
  final WeaponData? weapon;

  @override
  Widget build(BuildContext context) {
    final hp = (local?.hp ?? 0).clamp(0, local?.maxHp ?? 100).toDouble();
    final maxHp = (local?.maxHp ?? 100).toDouble();
    final frac = maxHp <= 0 ? 0.0 : (hp / maxHp).clamp(0.0, 1.0);
    final low = frac < .3;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _VitalPill(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GameGlyph(
                GameGlyphType.cross,
                size: 15,
                color: low ? AppColors.dangerText : AppColors.mint,
                strokeWidth: 2.4,
              ),
              const SizedBox(width: 6),
              _HealthBar(frac: frac, low: low),
              const SizedBox(width: 7),
              Text(
                '${hp.round()}',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                  color: low ? AppColors.dangerText : AppColors.cream,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _VitalPill(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (weapon != null)
                Container(
                  width: 30,
                  height: 30,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEADAB8),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFF2A2118), width: 1.2),
                  ),
                  child: WeaponIcon(weapon!.id, size: 25),
                )
              else
                const GameGlyph(
                  GameGlyphType.bullet,
                  size: 13,
                  color: AppColors.orange,
                ),
              const SizedBox(width: 5),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${local?.ammo ?? 0}',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                          color: (local?.ammo ?? 0) > 0
                              ? AppColors.cream
                              : AppColors.orange,
                        ),
                      ),
                      // A magazine glyph between the counts. `12 / 5` read
                      // like an impossible "12 of 5"; the pair of mags says
                      // the second number is spare magazines.
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 5, right: 2),
                          child: GameGlyph(
                            GameGlyphType.mags,
                            size: 10,
                            color: (local?.spare ?? 0) > 0
                                ? AppColors.mutedOnCard
                                : AppColors.dangerText,
                          ),
                        ),
                      ),
                      TextSpan(
                        text: '${local?.spare ?? 0}',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                          color: (local?.spare ?? 0) > 0
                              ? AppColors.mutedOnCard
                              : AppColors.dangerText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _VitalPill extends StatelessWidget {
  const _VitalPill({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 34),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.hudScrim,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.hairline, width: 1),
      ),
      child: child,
    );
  }
}

class _HealthBar extends StatelessWidget {
  const _HealthBar({required this.frac, required this.low});

  final double frac;
  final bool low;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 86,
      height: 7,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Stack(
          children: [
            Container(color: const Color(0x66240000)),
            FractionallySizedBox(
              widthFactor: frac,
              child: Container(color: low ? AppColors.red : AppColors.green),
            ),
          ],
        ),
      ),
    );
  }
}

class _TeamBars extends StatelessWidget {
  const _TeamBars({required this.state, required this.players});

  final MatchState state;
  final List<PlayerState> players;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final player in players) ...[
          Container(
            width: 4,
            height: 17,
            decoration: BoxDecoration(
              color: const Color(0x66240000),
              borderRadius: BorderRadius.circular(2),
            ),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: FractionallySizedBox(
                heightFactor: (player.hp / player.maxHp).clamp(0.0, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    color: player.dead || player.downed
                        ? AppColors.muted
                        : AppColors.green,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ],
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
  final Map<int, _StickTouch> _touches = {};
  bool _firing = false;
  bool _singleLatch = false;

  final ValueNotifier<int> _stickRevision = ValueNotifier(0);

  @override
  void dispose() {
    _stickRevision.dispose();
    widget.session.setShootHeld(false);
    widget.session.setMove(Offset.zero);
    widget.session.setAim(Offset.zero);
    super.dispose();
  }

  double _visualFor(Size size) {
    final scale =
        context.read<SettingsStore>().joystickScale.clamp(.7, 1.4).toDouble();
    return (size.shortestSide < 420 ? 122 : 150) * scale;
  }

  double _inputFor(Size size) => _visualFor(size) * .5;

  Offset _anchorFor(Size size, bool left, double visual) {
    final inset = size.shortestSide < 420 ? 12.0 : 18.0;
    return Offset(
      left ? inset + visual / 2 : size.width - inset - visual / 2,
      size.height - inset - visual / 2,
    );
  }

  void _sync() {
    final settings = context.read<SettingsStore>();
    final role = widget.session.localRole;
    final input = _inputFor(MediaQuery.sizeOf(context));
    var move = Offset.zero;
    var aim = Offset.zero;
    for (final touch in _touches.values) {
      var v = touch.current / input;
      if (v.distance > 1) v = v / v.distance;
      if (v.distance < .14) v = Offset.zero;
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
      final canAct = p != null && !p.dead && !p.downed;
      // Aim past the fire gate shoots. The gate no longer checks ammo: an
      // empty magazine must still pull the trigger so the simulation can
      // reload it, otherwise the gun appears to stop working.
      final firing =
          settings.autoFire && aim.distance > .42 && canAct;
      if (firing != _firing) {
        _firing = firing;
        if (firing) {
          // Automatic weapons read the held shoot flag. Semi-automatics get
          // one press per push because the input is not re-pulsed.
          widget.session.setShootHeld(true);
        } else {
          widget.session.setShootHeld(false);
        }
        _stickRevision.value++;
      } else if (!settings.autoFire) {
        // Single-shot mode: one trigger pulse per push, not a held burst.
        final hot = aim.distance > .42 && canAct;
        if (hot && !_singleLatch) {
          _singleLatch = true;
          widget.session.setShootHeld(true);
          _stickRevision.value++;
        } else if (!hot && _singleLatch) {
          _singleLatch = false;
          widget.session.setShootHeld(false);
        }
      }
    }
  }

  void _down(PointerDownEvent e, Size size) {
    if (_touches.length >= 2) return;
    final role = widget.session.localRole;
    final left = e.localPosition.dx < size.width / 2;
    final allowed = left
        ? (role == 'full' || role == 'mover')
        : (role == 'full' || role == 'gunner');
    if (!allowed) return;
    if (_touches.values.any((t) => t.left == left)) return;
    final visual = _visualFor(size);
    // Float the stick under the thumb. A fixed corner base made every touch
    // start at full deflection because the delta was measured from the
    // corner, not from the finger.
    final margin = visual / 2 + 4;
    final topInset = MediaQuery.paddingOf(context).top + 72;
    final origin = Offset(
      e.localPosition.dx.clamp(margin, size.width - margin).toDouble(),
      (e.localPosition.dy + topInset)
          .clamp(margin, size.height - margin)
          .toDouble(),
    );
    _touches[e.pointer] = _StickTouch(e.pointer, origin, left);
    _stickRevision.value++;
    _sync();
  }

  void _move(PointerMoveEvent e) {
    final touch = _touches[e.pointer];
    if (touch == null) return;
    final input = _inputFor(MediaQuery.sizeOf(context));
    final topInset = MediaQuery.paddingOf(context).top + 72;
    var delta = (e.localPosition + Offset(0, topInset)) - touch.origin;
    if (delta.distance > input) delta = delta / delta.distance * input;
    touch.current = delta;
    _stickRevision.value++;
    _sync();
  }

  void _up(PointerEvent e) {
    if (_touches.remove(e.pointer) == null) return;
    _stickRevision.value++;
    _sync();
  }

  Widget _stick({
    required _StickTouch? touch,
    required bool left,
    required Offset origin,
    required SettingsStore settings,
    required double visual,
    required bool enabled,
  }) {
    final input = _inputFor(MediaQuery.sizeOf(context));
    final current = touch?.current ?? Offset.zero;
    final value = current.distance > input
        ? current / current.distance
        : current / input;
    final active = touch != null && current.distance > 3;
    final baseAlpha =
        ((settings.joystickOpacity * .72).clamp(.18, .82) *
                (active ? 1.0 : .82))
            .clamp(.14, .82);
    final accent = left ? AppColors.mint : AppColors.orange;
    final knob = visual * .40;
    final travel = input - knob / 2;
    final center = touch?.origin ?? origin;
    final firing = !left && _firing;
    if (!enabled) return const SizedBox.shrink();
    return Positioned(
      left: center.dx - visual / 2,
      top: center.dy - visual / 2,
      child: IgnorePointer(
        child: SizedBox(
          width: visual,
          height: visual,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.ink.withValues(alpha: baseAlpha * .58),
                  border: Border.all(
                    color: AppColors.cream.withValues(alpha: baseAlpha * .95),
                    width: 2.0,
                  ),
                ),
              ),
              Container(
                width: visual * .6,
                height: visual * .6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: baseAlpha * .24),
                    width: 1.2,
                  ),
                ),
              ),
              if (!left && active)
                Container(
                  width: input * 2 * .42,
                  height: input * 2 * .42,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.orange.withValues(alpha: .42),
                      width: 1.4,
                    ),
                  ),
                ),
              if (firing)
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.orange.withValues(alpha: .92),
                      width: 2.6,
                    ),
                  ),
                ),
              Positioned(
                left: (visual - knob) / 2 + value.dx * travel,
                top: (visual - knob) / 2 + value.dy * travel,
                child: Container(
                  width: knob,
                  height: knob,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xE60A0E13),
                    border: Border.all(
                      color: accent.withValues(alpha: active ? .95 : .62),
                      width: active ? 2.4 : 1.8,
                    ),
                  ),
                  child: Center(
                    child: GameGlyph(
                      left ? GameGlyphType.move : GameGlyphType.target,
                      size: knob * .52,
                      color: AppColors.cream.withValues(
                        alpha: active ? 1 : .78,
                      ),
                      strokeWidth: 2.2,
                    ),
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        final visual = _visualFor(size);
        final actionRadius = size.shortestSide < 420 ? 30.0 : 36.0;
        final topInset = MediaQuery.paddingOf(context).top + 72;        final leftOrigin = _anchorFor(size, true, visual);
        final rightOrigin = _anchorFor(size, false, visual);
        final inset = size.shortestSide < 420 ? 12.0 : 18.0;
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
            ValueListenableBuilder<int>(
              valueListenable: _stickRevision,
              builder: (context, value, child) {
                final leftTouch =
                    _touches.values.where((t) => t.left).firstOrNull;
                final rightTouch =
                    _touches.values.where((t) => !t.left).firstOrNull;
                return Stack(
                  children: [
                    if (hasMove)
                      _stick(
                        touch: leftTouch,
                        left: true,
                        origin: leftOrigin,
                        settings: settings,
                        visual: visual,
                        enabled: true,
                      ),
                    if (hasAim)
                      _stick(
                        touch: rightTouch,
                        left: false,
                        origin: rightOrigin,
                        settings: settings,
                        visual: visual,
                        enabled: true,
                      ),
                  ],
                );
              },
            ),
            if (hasMove)
              Positioned(
                left: inset + visual + 12,
                bottom: inset + 60,
                child: _ActionButton(
                  radius: actionRadius,
                  onDown: () => widget.session.setInteractHeld(true),
                  onUp: () => widget.session.setInteractHeld(false),
                  // Glyph at ~61% of the disc: the kit's minimum legible
                  // ratio at 72 px. The old 46% read as a tiny toolbar icon.
                  child: GameGlyph(
                    GameGlyphType.hand,
                    size: actionRadius * 1.22,
                    strokeWidth: 1.6,
                  ),
                ),
              ),
            if (hasAim)
              Positioned(
                right: inset + visual + 12,
                bottom: inset + 60,
                child: _ActionButton(
                  radius: actionRadius,
                  onDown: widget.session.pressReload,
                  onUp: () {},
                  child: GameGlyph(
                    GameGlyphType.reload,
                    size: actionRadius * 1.22,
                    strokeWidth: 1.7,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ActionButton extends StatefulWidget {
  const _ActionButton({
    required this.radius,
    required this.onDown,
    required this.onUp,
    required this.child,
  });

  final double radius;
  final VoidCallback onDown;
  final VoidCallback onUp;
  final Widget child;

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) {
        setState(() => _down = true);
        widget.onDown();
      },
      onPointerUp: (_) {
        if (!_down) return;
        setState(() => _down = false);
        widget.onUp();
      },
      onPointerCancel: (_) {
        if (!_down) return;
        setState(() => _down = false);
        widget.onUp();
      },
      child: AnimatedScale(
        scale: _down ? .9 : 1,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        child: Container(
          width: widget.radius * 2,
          height: widget.radius * 2,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _down ? const Color(0xCC141B22) : const Color(0x99070A0D),
            border: Border.all(
              color: _down
                  ? AppColors.orange.withValues(alpha: .8)
                  : AppColors.cream.withValues(alpha: .38),
              width: 1.4,
            ),
          ),
          child: Center(child: widget.child),
        ),
      ),
    );
  }
}

class _PauseOverlay extends StatelessWidget {
  const _PauseOverlay({
    required this.isHost,
    required this.onResume,
    required this.onLobby,
    required this.onMenu,
  });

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
            child: Text(
              'وقفة',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.displayMedium
                  ?.copyWith(fontSize: 50),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'خذ نفس، الزومبي بيستنوك.',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'Cairo', color: AppColors.mutedOnCard),
          ),
          const SizedBox(height: 14),
          Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => onResume(),
            child: GameButton(
              label: 'استئناف',
              glyph: GameGlyphType.play,
              onPressed: onResume,
            ),
          ),
          const SizedBox(height: 8),
          if (isHost)
            GameButton(
              label: 'خروج للغرفة',
              glyph: GameGlyphType.users,
              style: GameButtonStyle.ghost,
              onPressed: onLobby,
            ),
          if (isHost) const SizedBox(height: 8),
          GameButton(
            label: 'خروج للقائمة',
            glyph: GameGlyphType.home,
            style: GameButtonStyle.danger,
            onPressed: onMenu,
          ),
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
        ? (state.levelIndex == StoryLevels.maxLevel
              ? 'النهاية'
              : 'خلصت المرحلة')
        : 'انتهت المباراة';
    return _Modal(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: AppColors.mint,
            ),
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
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: AppColors.cream,
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (story &&
              isHost &&
              success &&
              state.levelIndex < StoryLevels.maxLevel) ...[
            GameButton(
              label: 'المرحلة التالية',
              glyph: GameGlyphType.arrowRight,
              onPressed: onNext,
            ),
            const SizedBox(height: 8),
          ],
          if (story && isHost && failure) ...[
            GameButton(
              label: 'إعادة المحاولة',
              glyph: GameGlyphType.reload,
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
                style: TextStyle(
                  fontFamily: 'Cairo',
                  color: AppColors.mutedOnCard,
                ),
              ),
            ),
          if (isHost) ...[
            GameButton(
              label: 'الغرفة',
              glyph: GameGlyphType.users,
              onPressed: onLobby,
            ),
            const SizedBox(height: 8),
          ],
          GameButton(
            label: 'القائمة',
            glyph: GameGlyphType.home,
            style: GameButtonStyle.ghost,
            onPressed: onMenu,
          ),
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
      width: 420,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.hudScrim,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.hairline, width: 1),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'بوستر امبوستر',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w900,
              fontSize: 14,
              color: AppColors.yellow,
            ),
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
          Text(
            'الهروب',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.displayMedium
                ?.copyWith(fontSize: 44),
          ),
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
              glyph: GameGlyphType.warning,
              style: GameButtonStyle.danger,
              onPressed: () => onChoose('left'),
            ),
            const SizedBox(height: 8),
            GameButton(
              label: 'الطريق الأيمن — بوستر امبوستر',
              glyph: GameGlyphType.fire,
              onPressed: () => onChoose('right'),
            ),
          ] else
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'المضيف بيختار الطريق...',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  color: AppColors.cream,
                  fontSize: 16,
                ),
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
          const Icon(
            Icons.wifi_off_rounded,
            color: AppColors.dangerText,
            size: 48,
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Cairo',
              color: AppColors.cream,
              fontSize: 18,
            ),
          ),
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
            padding: EdgeInsets.all(
              MediaQuery.sizeOf(context).height < 420 ? 14 : 20,
            ),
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
          border: Border.all(color: AppColors.hairline, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: const [
            GameGlyph(GameGlyphType.pause, color: AppColors.yellow, size: 24),
            SizedBox(width: 10),
            Text(
              'المضيف في وضع الإيقاف',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w900,
                fontSize: 18,
                color: AppColors.cream,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

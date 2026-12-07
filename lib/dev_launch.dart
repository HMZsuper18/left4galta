import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'models/game_mode.dart';
import 'services/room_controller.dart';
import 'ui/screens/lobby_screen.dart';

class DevLaunch {
  const DevLaunch({
    this.autoHost,
    this.autoJoinIp,
    this.autoJoinCode,
    this.roomCode,
    this.autoStartMatch = false,
    this.duo = false,
    this.level = 0,
    this.escapeChoice,
    this.autoRetry = false,
    this.autoWin = false,
    this.autoNext = false,
    this.levelSelect,
    this.invincible = false,
  });

  final String? autoHost;
  final String? autoJoinIp;
  final String? autoJoinCode;
  final String? roomCode;
  final bool autoStartMatch;
  final bool duo;
  final int level;
  final String? escapeChoice;
  final bool autoRetry;
  final bool autoWin;
  final bool autoNext;
  final String? levelSelect;
  final bool invincible;

  bool get active => autoHost != null || autoJoinIp != null;

  static DevLaunch parse(List<String> args) {
    String? host;
    String? joinIp;
    String? joinCode;
    String? room;
    var autoStart = false;
    var duo = false;
    var level = 0;
    String? escapeChoice;
    var autoRetry = false;
    var autoWin = false;
    var autoNext = false;
    String? levelSelect;
    var invincible = false;
    for (final arg in args) {
      if (arg.startsWith('--auto-host=')) host = arg.substring('--auto-host='.length);
      if (arg.startsWith('--auto-join-ip=')) joinIp = arg.substring('--auto-join-ip='.length);
      if (arg.startsWith('--auto-join-code=')) joinCode = arg.substring('--auto-join-code='.length);
      if (arg.startsWith('--room-code=')) room = arg.substring('--room-code='.length);
      if (arg == '--auto-start') autoStart = true;
      if (arg == '--duo') duo = true;
      if (arg.startsWith('--level=')) level = int.tryParse(arg.substring('--level='.length)) ?? 0;
      if (arg.startsWith('--escape=')) escapeChoice = arg.substring('--escape='.length);
      if (arg == '--auto-retry') autoRetry = true;
      if (arg == '--auto-win') autoWin = true;
      if (arg == '--auto-next') autoNext = true;
      if (arg.startsWith('--level-select=')) levelSelect = arg.substring('--level-select='.length);
      if (arg == '--invincible') invincible = true;
    }
    return DevLaunch(
      autoHost: host,
      autoJoinIp: joinIp,
      autoJoinCode: joinCode,
      roomCode: room,
      autoStartMatch: autoStart,
      duo: duo,
      level: level,
      escapeChoice: escapeChoice,
      autoRetry: autoRetry,
      autoWin: autoWin,
      autoNext: autoNext,
      levelSelect: levelSelect,
      invincible: invincible,
    );
  }
}

class DevLaunchGate extends StatefulWidget {
  const DevLaunchGate({super.key, required this.config});
  final DevLaunch config;

  @override
  State<DevLaunchGate> createState() => _DevLaunchGateState();
}

class _DevLaunchGateState extends State<DevLaunchGate> {
  bool _started = false;
  bool _working = false;
  String? _failure;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    if (_started || _working) return;
    _working = true;
    final controller = context.read<RoomController>();
    try {
      if (widget.config.autoHost != null) {
        final mode = GameMode.fromWire(widget.config.autoHost!);
        final story = mode == GameMode.story2 || mode == GameMode.story4;
        await controller.hostRoom(
          mode: mode,
          solo: !widget.config.duo,
          code: widget.config.roomCode,
          level: widget.config.level > 0 ? widget.config.level : (story ? 1 : 0),
        );
        if (!mounted) return;
        if (controller.room == null) {
          _fail(controller.error ?? 'تعذر فتح الغرفة');
          return;
        }
        _started = true;
        controller.addListener(_maybeStart);
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LobbyScreen()));
        WidgetsBinding.instance.addPostFrameCallback((_) => _maybeStart());
      } else if (widget.config.autoJoinIp != null) {
        for (var attempt = 1; attempt <= 3 && controller.room == null; attempt++) {
          await controller.joinManual(
            host: widget.config.autoJoinIp!,
            port: 4243,
            code: widget.config.autoJoinCode ?? '',
          );
          if (controller.room != null || !mounted) break;
          await Future<void>.delayed(const Duration(milliseconds: 800));
        }
        if (!mounted) return;
        if (controller.room == null) {
          _fail(controller.error ?? 'تعذر الاتصال بالغرفة');
          return;
        }
        _started = true;
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LobbyScreen()));
      }
    } finally {
      _working = false;
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() => _failure = message);
  }

  void _maybeStart() {
    final controller = context.read<RoomController>();
    if (!widget.config.autoStartMatch) return;
    if (!controller.isHost || controller.room == null) return;
    final room = controller.room!;
    if (room.started) return;
    if (room.players.length < room.requiredPlayers) return;
    if (controller.startError.isNotEmpty) return;
    controller.startMatch();
  }

  @override
  void dispose() {
    context.read<RoomController>().removeListener(_maybeStart);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF061E26),
      body: Center(
        child: _failure == null
            ? const CircularProgressIndicator()
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _failure!,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(color: Colors.white, fontSize: 18),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () {
                      setState(() => _failure = null);
                      _run();
                    },
                    child: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
      ),
    );
  }
}


class DevRuntime {
  static String? escapeChoice;
  static bool autoRetry = false;
  static bool autoWin = false;
  static bool autoNext = false;
  static bool invincible = false;
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../models/game_mode.dart';
import '../models/match_config.dart';
import '../models/story_level.dart';
import '../net/snapshot_codec.dart';
import '../services/story_levels.dart';
import 'arena.dart';
import 'match_state.dart';
import 'simulation.dart';

class MatchSession extends ChangeNotifier {
  MatchSession({
    required this.config,
    required this.isHost,
    required this.host,
    required this.udpPort,
    required int localId,
    this.peerToken,
    this.hostTokens = const {},
  }) : localPeerId = localId {
    localPawnId = _findLocalPawn(localId);
    arena = ArenaGenerator.generate(
      seed: config.seed,
      mode: config.mode.wire,
      pawnCount: config.assignments.length,
      pvp: config.mode.isPvp,
    );
    if (isHost) {
      _simulation = GameSimulation(config: config, arena: arena, localId: localPawnId);
      state = _simulation!.state;
    } else {
      state = _clientState();
    }
  }

  int _findLocalPawn(int peerId) {
    for (final assignment in config.assignments) {
      for (final member in assignment.members) {
        if ((member['peer'] as num).toInt() == peerId) return assignment.id;
      }
    }
    return 0;
  }

  final MatchConfig config;
  final bool isHost;
  final String host;
  final int udpPort;
  final int localPeerId;
  late final int localPawnId;
  late final ArenaMap arena;
  late final MatchState state;
  GameSimulation? _simulation;

  RawDatagramSocket? _socket;
  InternetAddress? _hostAddress;
  final Map<int, InternetAddress> _peerAddresses = {};
  final Map<int, int> _peerPorts = {};
  Timer? _loop;
  Timer? _snapshotTimer;
  Timer? _watchdog;
  int _lastSnapshotTick = -1;
  int _lastSnapshotGroup = -1;
  final Map<int, DateTime> _inputSeen = {};
  int _seq = 0;
  String? error;
  bool _running = false;
  bool paused = false;

  /// Per-peer secret handed out by the lobby when the guest joins. Every UDP
  /// input packet must carry it, so a random LAN device cannot drive a pawn.
  final String? peerToken;

  /// Host side: peer id to token, from the lobby room roster.
  final Map<int, String> hostTokens;

  /// Host side: the only peer ids allowed to send input.
  final Map<int, int> _lastSeq = {};
  late final Set<int> _knownPeers = {
    for (final a in config.assignments)
      for (final m in a.members) (m['peer'] as num).toInt(),
  };

  /// Guest side: chunks of the snapshot currently being reassembled, plus a
  /// timestamp used to detect a host that stopped sending.
  final SnapshotAssembler _assembler = SnapshotAssembler();
  int _snapshotGroup = 0;
  DateTime _lastSnapshotAt = DateTime.now();
  static const snapshotTimeout = Duration(seconds: 4);

  InputState _input = const InputState();
  bool _shootHeld = false;
  bool _interactHeld = false;
  DateTime _lastHostTick = DateTime.now();

  /// The input the local player is holding right now. The renderer uses this
  /// to rotate the local pawn immediately instead of waiting for the next
  /// 15 Hz snapshot (which reads as a stuttering aim stick on a guest).
  Offset get localMove => _input.move;
  Offset get localAim => _input.aim;
  bool get localFiring => _shootHeld;
  bool get localReloading => _input.reload;
  bool get localInteracting => _interactHeld;

  String get localRole {
    for (final assignment in config.assignments) {
      for (final member in assignment.members) {
        if ((member['peer'] as num).toInt() == localPeerId) return member['role'] as String? ?? 'full';
      }
    }
    return 'full';
  }

  bool get hasAim => localRole == 'full' || localRole == 'gunner';
  bool get hasMove => localRole == 'full' || localRole == 'mover';

  MatchState _clientState() {
    final players = <int, PlayerState>{};
    for (var i = 0; i < config.assignments.length; i++) {
      final assignment = config.assignments[i];
      final members = assignment.members
          .map((m) => PlayerMember(
                peerId: (m['peer'] as num).toInt(),
                role: m['role'] as String? ?? 'full',
              ))
          .toList();
      final spawn = arena.spawns.isEmpty ? const Offset(960, 576) : arena.spawns[i % arena.spawns.length];
      players[assignment.id] = PlayerState(
        id: assignment.id,
        name: assignment.name,
        team: assignment.team,
        members: members,
        pos: spawn,
      );
    }
    final pickups = <int, PickupState>{};
    for (final p in arena.pickups) {
      pickups[p.id] = PickupState(id: p.id, kind: p.kind, weaponId: p.weapon, pos: p.pos);
    }
    final level = StoryLevels.forConfig(config.mode, config.level);
    return MatchState(
      config: config,
      arena: arena,
      players: players,
      zombies: {},
      pickups: pickups,
      hazards: {},
      matchType: config.matchType.isEmpty ? 'none' : config.matchType,
      matchLimit: config.matchLimit,
      localId: localPawnId,
      isHost: false,
      wave: 1,
      tier: 1,
      levelIndex: level?.index ?? 0,
      levelChapter: level?.chapter ?? 0,
      levelTitle: level?.title ?? '',
      objectiveType: level?.objective.name ?? '',
      objectiveText: level?.objectiveText ?? '',
      objectiveTarget: level == null
          ? 0
          : switch (level.objective) {
              StoryObjective.survive => level.waves,
              StoryObjective.kill => level.target,
              StoryObjective.collect => level.target,
              StoryObjective.reach => level.duration.round(),
              StoryObjective.defend => level.duration.round(),
              StoryObjective.boss => 1,
              StoryObjective.escape => 1,
            },
      objectiveActive: level != null,
      objectiveMaxTime: level?.duration ?? 0,
    );
  }

  void chooseEscape(String side) {
    if (isHost) _simulation?.chooseEscape(side);
  }

  void debugFinishLevel({bool success = true}) {
    if (!isHost) return;
    state.ended = true;
    state.levelComplete = success;
    state.levelFailed = !success;
    state.resultText = success
        ? (state.levelIndex == 50
            ? (config.mode == GameMode.story4 ? 'هربتوا كلكم، وانتهى الموسم الأول' : 'هربت أنت وصاحبك، وانتهى الموسم الأول')
            : 'أحسنت!')
        : 'فشلت المرحلة';
    state.scoreLine = 'المرحلة ${state.levelIndex}';
    notifyListeners();
  }

  void debugEscapePending() {
    if (!isHost) return;
    state.escapeChoicePending = true;
    state.objectiveType = 'escape';
    state.objectiveText = 'اهرب من الغابة';
    state.objectiveTarget = 1;
    state.objectiveProgress = 1;
    notifyListeners();
  }

  Future<void> start() async {
    if (_running) return;
    _running = true;
    try {
      if (isHost) {
        _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, udpPort);
        _socket!.broadcastEnabled = true;
        _socket!.listen(_onHostPacket);
        _lastHostTick = DateTime.now();
        _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _hostTick());
        _snapshotTimer = Timer.periodic(const Duration(milliseconds: 66), (_) => _sendSnapshot());      } else {
        _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
        _hostAddress = InternetAddress(host);
        _socket!.listen(_onClientPacket);
        _loop = Timer.periodic(const Duration(milliseconds: 20), (_) => _sendInput());
        _lastSnapshotAt = DateTime.now();
        _watchdog = Timer.periodic(const Duration(seconds: 1), (_) => _checkHostAlive());
      }
    } catch (e) {
      error = 'تعذر بدء الاتصال';
      notifyListeners();
    }
  }

  void setMove(Offset value) {
    _input = InputState(
      move: value,
      aim: _input.aim,
      shoot: _shootHeld,
      shootPressed: _input.shootPressed,
      reload: _input.reload,
      interact: _interactHeld,
      interactPressed: _input.interactPressed,
    );
    _predictLocalAim(value, _input.aim);
  }

  void setAim(Offset value) {
    _input = InputState(
      move: _input.move,
      aim: value,
      shoot: _shootHeld,
      shootPressed: _input.shootPressed,
      reload: _input.reload,
      interact: _interactHeld,
      interactPressed: _input.interactPressed,
    );
    _predictLocalAim(_input.move, value);
  }

  /// A guest should see its own pawn face the stick immediately, not at the
  /// next 15 Hz snapshot. The host stays authoritative and corrects this.
  void _predictLocalAim(Offset move, Offset aim) {
    if (isHost) return;
    final player = state.localPlayer;
    if (player == null) return;
    if (aim.distance > .12) {
      player.aim = aim / aim.distance;
    } else if (move.distance > .12) {
      player.aim = move / move.distance;
    }
  }

  void setShootHeld(bool value) {
    _shootHeld = value;
    if (value) {
      _input = InputState(
        move: _input.move,
        aim: _input.aim,
        shoot: true,
        shootPressed: true,
        reload: _input.reload,
        interact: _interactHeld,
        interactPressed: _input.interactPressed,
      );
    }
  }

  void pressReload() {
    _input = InputState(
      move: _input.move,
      aim: _input.aim,
      shoot: _shootHeld,
      shootPressed: _input.shootPressed,
      reload: true,
      interact: _interactHeld,
      interactPressed: _input.interactPressed,
    );
  }

  void setInteractHeld(bool value) {
    _interactHeld = value;
    _input = InputState(
      move: _input.move,
      aim: _input.aim,
      shoot: _shootHeld,
      shootPressed: _input.shootPressed,
      reload: _input.reload,
      interact: value,
      interactPressed: value || _input.interactPressed,
    );
  }

  InputState _consumeInput() {
    final out = InputState(
      move: _input.move,
      aim: _input.aim,
      shoot: _shootHeld,
      shootPressed: _input.shootPressed,
      reload: _input.reload,
      interact: _interactHeld,
      interactPressed: _input.interactPressed,
    );
    _input = InputState(
      move: _input.move,
      aim: _input.aim,
      shoot: _shootHeld,
      shootPressed: false,
      reload: false,
      interact: _interactHeld,
      interactPressed: false,
    );
    return out;
  }

  void _hostTick() {
    final now = DateTime.now();
    if (_simulation == null || paused) {
      _lastHostTick = now;
      return;
    }
    for (final peer in _inputSeen.keys.toList()) {
      if (now.difference(_inputSeen[peer]!) <= const Duration(milliseconds: 400)) continue;
      // A locked phone or a Wi-Fi drop must not leave move/shoot held forever.
      _simulation!.setInput(peer, const InputState());
      _inputSeen.remove(peer);
    }
    _simulation!.setInput(localPeerId, _consumeInput());
    // Step once with real elapsed time. Running up to six fixed 1/60 steps per
    // late 16 ms timer made a janky frame even more expensive (a feedback
    // loop) and pinned the UI isolate. A single clamped step keeps wall-clock
    // speed without multiplying work under load.
    var elapsed = now.difference(_lastHostTick).inMicroseconds / 1000000.0;
    _lastHostTick = now;
    if (elapsed <= 0) return;
    if (elapsed > .05) elapsed = .05;
    _simulation!.update(elapsed);
  }

  void _sendSnapshot() {
    if (_socket == null || _simulation == null) return;
    state.hostPaused = paused;
    if (_peerAddresses.isEmpty) {
      notifyListeners();
      return;
    }
    // Chunked so a full horde never produces a fragmenting datagram.
    _snapshotGroup++;
    final frames = SnapshotCodec.encode(state.toSnapshot(), _snapshotGroup);
    for (final entry in _peerAddresses.entries) {
      final port = _peerPorts[entry.key];
      if (port == null) continue;
      for (final frame in frames) {
        try {
          _socket!.send(utf8.encode(jsonEncode(frame)), entry.value, port);
        } catch (_) {}
      }
    }
    notifyListeners();
  }

  void _sendInput() {
    if (_socket == null || _hostAddress == null || paused) return;
    _seq++;
    final packet = _consumeInput().toJson(localPeerId, _seq);
    final token = peerToken;
    if (token != null) packet['k'] = token;
    final data = utf8.encode(jsonEncode(packet));
    try {
      _socket!.send(data, _hostAddress!, udpPort);
    } catch (_) {}
  }

  void _checkHostAlive() {
    if (isHost || error != null || !_running) return;
    if (DateTime.now().difference(_lastSnapshotAt) <= snapshotTimeout) return;
    error = 'انقطع الاتصال بالمضيف';
    _watchdog?.cancel();
    _watchdog = null;
    _loop?.cancel();
    _loop = null;
    notifyListeners();
  }

  void _onHostPacket(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    final datagram = _socket?.receive();
    if (datagram == null) return;
    final text = utf8.decode(datagram.data, allowMalformed: true);
    final map = _decode(text);
    if (map == null || map['t'] != 'i') return;
    final peerId = (map['id'] as num?)?.toInt() ?? -1;
    if (peerId < 0 || !_knownPeers.contains(peerId)) return;
    // Every input must carry the token the lobby issued to that peer.
    final token = hostTokens[peerId];
    if (token == null || map['k'] != token) return;
    final seq = (map['s'] as num?)?.toInt() ?? 0;
    final last = _lastSeq[peerId];
    if (last != null && seq <= last) return;
    _lastSeq[peerId] = seq;
    _inputSeen[peerId] = DateTime.now();
    _peerAddresses[peerId] = datagram.address;
    _peerPorts[peerId] = datagram.port;
    _simulation?.setInput(peerId, InputState.fromJson(map));
  }

  void _onClientPacket(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    final datagram = _socket?.receive();
    if (datagram == null) return;
    final host = _hostAddress;
    if (host != null && datagram.address != host) return;
    final map = _decode(utf8.decode(datagram.data, allowMalformed: true));
    if (map == null || map['t'] != 's') return;
    final snapshot = _assembler.add(map);
    if (snapshot == null) return;
    _lastSnapshotAt = DateTime.now();
    if (snapshot['tick'] is! num) return;
    final group = (snapshot['_g'] as num?)?.toInt() ?? -1;
    if (group >= 0 && group <= _lastSnapshotGroup) return;
    final tick = (snapshot['tick'] as num).toInt();
    if (tick < _lastSnapshotTick) return;
    final hostPaused = (snapshot['pz'] as num?)?.toInt() == 1;
    if (tick == _lastSnapshotTick && hostPaused == state.hostPaused) return;
    try {
      state.applySnapshot(snapshot);
      _lastSnapshotTick = tick;
      if (group >= 0) _lastSnapshotGroup = group;
      notifyListeners();
    } catch (_) {
      // A malformed or cut-off snapshot is dropped, not fatal.
    }
  }

  Map<String, dynamic>? _decode(String text) {
    try {
      final value = jsonDecode(text);
      if (value is Map) return value.cast<String, dynamic>();
    } catch (_) {}
    return null;
  }

  void setPaused(bool value) {
    paused = value;
    state.hostPaused = value;
    notifyListeners();
  }

  Future<void> stop() async {
    _loop?.cancel();
    _snapshotTimer?.cancel();
    _watchdog?.cancel();
    _loop = null;
    _snapshotTimer = null;
    _watchdog = null;
    _assembler.clear();
    _socket?.close();
    _socket = null;
    _running = false;
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}

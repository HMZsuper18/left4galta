import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/discovered_room.dart';
import '../models/game_mode.dart';
import '../models/match_config.dart';
import '../models/room.dart';
import '../net/lobby_client.dart';
import 'audio_service.dart';
import 'story_levels.dart';
import '../net/lobby_server.dart';
import 'lan_service.dart';

typedef MatchStartCallback = void Function(
  MatchConfig config, {
  required bool isHost,
  required String host,
  required int udpPort,
});

/// Pure lobby start gate, kept outside [RoomController] so the rules can be
/// tested without opening sockets. Story modes accept a partial squad;
/// PvP still demands the exact head count.
String startErrorFor(RoomSnapshot? room, {required bool isHost}) {
  if (room == null || !isHost) return 'أنت لست المضيف';
  final joined = room.players.length;
  if (!room.mode.allowsPlayerCount(joined)) {
    if (room.mode.isStory) {
      return 'عدد اللاعبين غير مناسب ($joined/${room.mode.requiredPlayers})';
    }
    return 'انتظر اكتمال اللاعبين ($joined/${room.mode.requiredPlayers})';
  }
  final seats = room.players.map((p) => p.seat).toList()..sort();
  for (var i = 0; i < seats.length; i++) {
    if (seats[i] != i) return 'رتب المقاعد أولاً';
  }
  if (room.isPvp) {
    if (room.matchType != 'time' && room.matchType != 'kills') return 'اختر نوع المباراة';
    if (room.matchLimit <= 0) return 'اختر حد المباراة';
  }
  return '';
}

class RoomController extends ChangeNotifier {
  RoomController(this._lan);

  final LanService _lan;
  final _random = Random();

  RoomSnapshot? room;
  int? myId;
  bool isHost = false;
  String? error;
  bool busy = false;
  DateTime? _busySince;
  int _opToken = 0;
  String? _hostIp;
  int _wsPort = 0;
  int _udpPort = 0;
  bool _permissionChecked = false;

  LobbyServer? _server;
  LobbyClient? _client;
  StreamSubscription? _clientMessages;
  StreamSubscription? _clientClosed;
  Completer<void>? _joinCompleter;

  /// Host side: token issued to each joined peer, used to authenticate its UDP
  /// match packets. Guest side: the token this phone received on join.
  final Map<int, String> _peerTokens = {};
  String? _matchToken;

  String? get matchToken => _matchToken;
  Map<int, String> get matchPeerTokens => Map.unmodifiable(_peerTokens);

  MatchStartCallback? onMatchStart;
  VoidCallback? onRestart;
  VoidCallback? onReturnToLobby;
  _PendingStart? _pendingStart;
  bool _startDispatched = false;

  void clearMatchStartHandler(MatchStartCallback handler) {
    if (identical(onMatchStart, handler)) onMatchStart = null;
  }

  void setMatchStartHandler(MatchStartCallback? handler) {
    onMatchStart = handler;
    final pending = _pendingStart;
    if (handler != null && pending != null) {
      _pendingStart = null;
      handler(pending.config, isHost: pending.isHost, host: pending.host, udpPort: pending.udpPort);
    }
  }

  void _dispatchMatchStart(MatchConfig config, {required bool isHost, required String host, required int udpPort}) {
    final handler = onMatchStart;
    if (handler == null) {
      _pendingStart = _PendingStart(config: config, isHost: isHost, host: host, udpPort: udpPort);
      return;
    }
    handler(config, isHost: isHost, host: host, udpPort: udpPort);
  }
  Stream<List<DiscoveredRoom>> get discoveredRooms => _lan.rooms;
  List<DiscoveredRoom> get currentRooms => _lan.currentRooms;
  bool get inRoom => room != null;
  String get hostIp => _hostIp ?? '';
  int get wsPort => _wsPort;
  int get udpPort => _udpPort;

  void clearError() {
    error = null;
    notifyListeners();
  }

  int _beginOp() {
    final token = ++_opToken;
    busy = true;
    _busySince = DateTime.now();
    return token;
  }

  void _endOp(int token) {
    if (token != _opToken) return;
    busy = false;
    _busySince = null;
  }

  bool get _busyStale {
    final since = _busySince;
    return busy && since != null && DateTime.now().difference(since) > const Duration(seconds: 25);
  }

  Future<bool> _ensureLan() async {
    if (!_permissionChecked) {
      final ok = await _lan.ensureLocalNetworkPermission();
      _permissionChecked = true;
      if (!ok) {
        error = 'لازم تسمح بالوصول للشبكة المحلية';
        notifyListeners();
        return false;
      }
    }
    return true;
  }

  Future<void> startDiscovery() async {
    if (!await _ensureLan()) return;
    if (!await _lan.bindWifi()) {
      error = 'اتصل بشبكة واي فاي أولاً';
      notifyListeners();
      return;
    }
    await _lan.startDiscovery();
  }

  Future<void> stopDiscovery() async {
    await _lan.stopDiscovery();
  }

  Future<void> hostRoom({required GameMode mode, bool solo = true, String? code, int level = 0}) async {
    if (busy && !_busyStale) return;
    final token = _beginOp();
    error = null;
    notifyListeners();
    try {
      final lan = await _ensureLan().timeout(const Duration(seconds: 8), onTimeout: () => false);
      if (!lan) {
        error = 'محتاجين صلاحية الشبكة المحلية';
        return;
      }
      await _leaveInternal().timeout(const Duration(seconds: 8));
      if (!await _lan.bindWifi()) {
        error = 'اتصل بشبكة واي فاي أولاً';
        return;
      }
      final ip = await _lan.localIp();
      if (ip == null || ip.isEmpty) {
        error = 'مش قادرين نلاقي عنوان الواي فاي';
        return;
      }
      final roomCode = code ?? (1000 + _random.nextInt(9000)).toString();
      final server = LobbyServer();
      final port = await server.start().timeout(const Duration(seconds: 6), onTimeout: () => throw StateError('bind timeout'));
      _server = server;
      _hostIp = ip;
      _wsPort = port;
      _udpPort = port + 1;
      isHost = true;
      myId = 1;
      room = RoomSnapshot.initial(code: roomCode, hostName: 'المضيف').copyWith(
        mode: mode,
        solo: mode.forcesSolo ? true : solo,
        matchType: mode.isPvp ? 'time' : '',
        matchLimit: mode.isPvp ? 180 : 0,
        level: level,
      );
      server.onMessage = (peerId, message) => _onServerMessage(peerId, message);
      server.onDisconnect = (peerId) => _onRemoteLeft(peerId);
      await _lan.startAdvertising(code: roomCode, port: port, name: 'ليفت فور جلطة');
      _syncRoom();
    } catch (e) {
      error = 'تعذر فتح الغرفة';
      await _leaveInternal(keepError: true).timeout(const Duration(seconds: 5), onTimeout: () {});
    } finally {
      _endOp(token);
      notifyListeners();
    }
  }

  Future<void> joinByCode(String code) async {
    final normalized = code.trim();
    if (normalized.length != 4) {
      error = 'كود الغرفة ٤ أرقام';
      notifyListeners();
      return;
    }
    final existing = _lan.currentRooms.where((r) => r.code == normalized).toList();
    if (existing.isNotEmpty) {
      await joinRoom(existing.first);
      return;
    }
    final token = _beginOp();
    error = null;
    notifyListeners();
    try {
      await startDiscovery();
      final completer = Completer<DiscoveredRoom>();
      final sub = _lan.rooms.listen((rooms) {
        final match = rooms.where((r) => r.code == normalized).toList();
        if (match.isNotEmpty && !completer.isCompleted) {
          completer.complete(match.first);
        }
      });
      final found = await completer.future.timeout(const Duration(seconds: 6), onTimeout: () => throw StateError('not found'));
      await sub.cancel();
      await joinRoom(found, alreadyBusy: true);
    } catch (_) {
      error = 'مالقيناش الغرفة. جرّب QR أو عنوان IP';
    } finally {
      _endOp(token);
      notifyListeners();
    }
  }

  Future<void> joinRoom(DiscoveredRoom discovered, {bool alreadyBusy = false}) async {
    await joinManual(
      host: discovered.host,
      port: discovered.port,
      code: discovered.code,
      alreadyBusy: alreadyBusy,
    );
  }

  Future<void> joinManual({
    required String host,
    required int port,
    required String code,
    bool alreadyBusy = false,
  }) async {
    if (busy && !alreadyBusy && !_busyStale) return;
    final token = alreadyBusy ? _opToken : _beginOp();
    if (!alreadyBusy) {
      error = null;
      notifyListeners();
    }
    try {
      if (!await _ensureLan()) return;
      if (!await _lan.bindWifi()) {
        error = 'اتصل بشبكة واي فاي أولاً';
        return;
      }
      await _leaveInternal(keepLan: true);
      final client = LobbyClient();
      _client = client;
      _joinCompleter = Completer<void>();
      _hostIp = host;
      _wsPort = port;
      _udpPort = port + 1;
      isHost = false;
      await client.connect(host: host, port: port);
      _clientMessages = client.messages.listen(_onClientMessage);
      _clientClosed = client.closed.listen((_) {
        if (_joinCompleter != null && !_joinCompleter!.isCompleted) {
          _joinCompleter!.completeError(StateError('closed'));
        }
        if (room != null) {
          error = 'انقطع الاتصال بالمضيف';
          notifyListeners();
        }
      });
      client.send({'t': 'join', 'code': code, 'name': 'لاعب'});
      await _joinCompleter!.future.timeout(const Duration(seconds: 7));
      await _lan.stopDiscovery();
      _syncRoom();
    } catch (_) {
      error ??= 'تعذر الاتصال بالغرفة';
      await _leaveInternal(keepError: true);
    } finally {
      _endOp(token);
      notifyListeners();
    }
  }

  void _onServerMessage(int peerId, Map<String, dynamic> message) {
    try {
      _handleServerMessage(peerId, message);
    } catch (_) {
      // Never let one malformed guest packet kill the host's message stream.
      _server?.send(peerId, {'t': 'error', 'message': 'رسالة غير مفهومة'});
    }
  }

  void _handleServerMessage(int peerId, Map<String, dynamic> message) {
    final type = message['t'] as String?;
    if (type == 'join') {
      final rawCode = message['code'];
      final code = rawCode is String ? rawCode : '';
      final rawName = message['name'];
      final name = (rawName is String ? rawName : 'لاعب').trim();
      if (room == null || room!.started || code != room!.code) {
        _server?.send(peerId, {'t': 'error', 'message': 'كود الغرفة غلط'});
        return;
      }
      if (room!.players.length >= room!.requiredPlayers) {
        _server?.send(peerId, {'t': 'error', 'message': 'الغرفة كاملة'});
        return;
      }
      final seat = _firstFreeSeat(room!);
      if (seat < 0) {
        _server?.send(peerId, {'t': 'error', 'message': 'مفيش مقعد'});
        return;
      }
      final existing = room!.players.where((p) => p.id == peerId).firstOrNull;
      final player = RoomPlayer(
        id: peerId,
        name: name.isEmpty ? 'لاعب ${peerId - 1}' : name,
        seat: existing?.seat ?? seat,
        pair: existing?.pair ?? -1,
        role: existing?.role ?? (room!.solo ? 'full' : 'mover'),
        ready: true,
      );
      // A rejoin from the same socket replaces its old entry instead of
      // adding a duplicate player.
      room = room!.copyWith(
        players: [...room!.players.where((p) => p.id != peerId), player],
        message: '',
      );
      _peerTokens[peerId] = _server!.tokenFor(peerId);
      AudioService.instance.play(Sfx.join, gain: .7);
      _server?.send(peerId, {
        't': 'welcome',
        'id': peerId,
        'token': _peerTokens[peerId],
        'room': room!.toJson(),
      });
      _syncRoom();
    } else if (type == 'ping') {
      _server?.send(peerId, {'t': 'pong'});
    }
  }

  void _onClientMessage(Map<String, dynamic> message) {
    final type = message['t'] as String?;
    if (type == 'welcome') {
      myId = (message['id'] as num?)?.toInt();
      final snapshot = message['room'];
      if (snapshot is Map) {
        room = RoomSnapshot.fromJson(snapshot.cast<String, dynamic>());
        _wsPort = _wsPort == 0 ? 4243 : _wsPort;
        _udpPort = _wsPort + 1;
      }
      if (_joinCompleter != null && !_joinCompleter!.isCompleted) {
        _joinCompleter!.complete();
      }
      final token = message['token'];
      if (token is String && token.isNotEmpty) _matchToken = token;
      notifyListeners();
    } else if (type == 'room') {
      final snapshot = message['room'];
      if (snapshot is Map) {
        room = RoomSnapshot.fromJson(snapshot.cast<String, dynamic>());
        notifyListeners();
      }
    } else if (type == 'start') {
      final raw = message['config'];
      if (raw is Map) {
        final config = MatchConfig.fromJson(raw.cast<String, dynamic>());
        final advertised = message['host'] as String?;
        if ((_hostIp == null || _hostIp!.isEmpty) && advertised != null && advertised.isNotEmpty) {
          _hostIp = advertised;
        }
        _udpPort = (message['udpPort'] as num?)?.toInt() ?? _udpPort;
        _dispatchMatchStart(config, isHost: false, host: _hostIp ?? '', udpPort: _udpPort);
      }
    } else if (type == 'restart') {
      onRestart?.call();
    } else if (type == 'lobby') {
      room = room?.copyWith(started: false);
      notifyListeners();
      onReturnToLobby?.call();
    } else if (type == 'error') {
      error = message['message'] as String? ?? 'خطأ في الغرفة';
      if (_joinCompleter != null && !_joinCompleter!.isCompleted) {
        _joinCompleter!.completeError(StateError(error!));
      }
      notifyListeners();
    }
  }

  void _onRemoteLeft(int peerId) {
    if (room == null) return;
    final players = room!.players.where((p) => p.id != peerId).toList();
    _peerTokens.remove(peerId);
    room = room!.copyWith(players: players, message: 'خرج لاعب');
    _syncRoom();
  }

  int _firstFreeSeat(RoomSnapshot snapshot) {
    for (var s = 0; s < snapshot.requiredPlayers; s++) {
      if (!snapshot.players.any((p) => p.seat == s)) return s;
    }
    return -1;
  }

  void _syncRoom() {
    if (room == null) return;
    if (isHost) {
      _server?.broadcast({'t': 'room', 'room': room!.toJson()});
    }
    notifyListeners();
  }

  void setMode(GameMode mode) {
    if (room == null || !isHost) return;
    if (room!.players.length > mode.requiredPlayers) return;
    final players = room!.players
        .asMap()
        .entries
        .map((e) => e.value.copyWith(seat: e.key))
        .toList();
    room = room!.copyWith(
      mode: mode,
      solo: mode.forcesSolo ? true : room!.solo,
      players: players,
      matchType: mode.isPvp && room!.matchType.isEmpty ? 'time' : room!.matchType,
      matchLimit: mode.isPvp && room!.matchLimit == 0 ? 180 : room!.matchLimit,
      level: mode.isPvp ? 0 : (room!.level == 0 ? 1 : room!.level),
      message: '',
    );
    _syncRoom();
  }

  void setSolo(bool solo) {
    if (room == null || !isHost || room!.mode.forcesSolo) return;
    final players = room!.players
        .map((p) => p.copyWith(pair: -1, role: solo ? 'full' : 'mover'))
        .toList();
    room = room!.copyWith(solo: solo, players: players, message: '');
    _syncRoom();
  }

  void setLevel(int level) {
    if (room == null || !isHost) return;
    room = room!.copyWith(level: level);
    _syncRoom();
  }

  void setMatchRule(String type, int limit) {
    if (room == null || !isHost) return;
    room = room!.copyWith(matchType: type, matchLimit: limit);
    _syncRoom();
  }

  void movePlayer(int playerId, int seat) {
    if (room == null || !isHost) return;
    if (seat < 0 || seat >= room!.requiredPlayers) return;
    final target = room!.players.firstWhere(
      (p) => p.seat == seat,
      orElse: () => const RoomPlayer(id: -1, name: '', seat: -1, pair: -1, role: '', ready: false),
    );
    final players = room!.players.map((p) {
      if (p.id == playerId) return p.copyWith(seat: seat);
      if (target.id >= 0 && p.id == target.id) {
        final oldSeat = room!.players.firstWhere((x) => x.id == playerId).seat;
        return p.copyWith(seat: oldSeat);
      }
      return p;
    }).toList();
    room = room!.copyWith(players: players, message: '');
    _syncRoom();
  }

  void pairPlayers(int a, int b) {
    if (room == null || !isHost) return;
    var pairId = 0;
    final used = room!.players.map((p) => p.pair).where((p) => p >= 0).toSet();
    while (used.contains(pairId)) {
      pairId++;
    }
    final players = room!.players.map((p) {
      if (p.id == a) return p.copyWith(pair: pairId, role: 'mover');
      if (p.id == b) return p.copyWith(pair: pairId, role: 'gunner');
      return p;
    }).toList();
    room = room!.copyWith(players: players, message: '');
    _syncRoom();
  }

  void unpairAll() {
    if (room == null || !isHost) return;
    final players = room!.players
        .map((p) => p.copyWith(pair: -1, role: room!.solo ? 'full' : 'mover'))
        .toList();
    room = room!.copyWith(players: players, message: '');
    _syncRoom();
  }

  String get startError => startErrorFor(room, isHost: isHost);

  /// True when a story run starts with fewer phones than the mode's full
  /// squad, i.e. the zombie budget is scaled down for this match.
  bool get soloScaled {
    final current = room;
    if (current == null || !current.mode.isStory) return false;
    return current.players.length < current.mode.requiredPlayers;
  }

  void restartMatch() {
    if (room == null || !isHost) return;
    _server?.broadcast({'t': 'restart'});
    onRestart?.call();
  }

  DateTime? _lastLevelStartAt;
  int? _lastLevelStartLevel;

  void startLevel(MatchConfig config) {
    if (room == null || !isHost) return;
    final now = DateTime.now();
    if (_lastLevelStartLevel == config.level &&
        _lastLevelStartAt != null &&
        now.difference(_lastLevelStartAt!) < const Duration(milliseconds: 600)) {
      return;
    }
    _lastLevelStartLevel = config.level;
    _lastLevelStartAt = now;
    room = room!.copyWith(level: config.level, started: true, message: '');
    _server?.broadcast({
      't': 'start',
      'config': config.toJson(),
      'host': _hostIp,
      'udpPort': _udpPort,
    });
    _syncRoom();
    onMatchStart?.call(config, isHost: true, host: _hostIp ?? '', udpPort: _udpPort);
  }

  Future<void> startMatch() async {
    final current = room;
    if (current == null || !isHost) return;
    if (_startDispatched) return;
    final validation = startError;
    if (validation.isNotEmpty) {
      error = validation;
      notifyListeners();
      return;
    }
    _startDispatched = true;
    // A story run with a single joined phone is always full-control: there is
    // no partner to split move/aim with, whatever the lobby toggle says.
    final soloRun = current.solo || (current.mode.isStory && current.players.length == 1);
    var players = current.players;
    if (!soloRun && current.mode != GameMode.pvp1v1) {
      players = _autoPair(players);
    }
    final assignments = _buildAssignments(current.mode, soloRun, players);
    final storyLevel = StoryLevels.forConfig(current.mode, current.level);
    final config = MatchConfig(
      mode: current.mode,
      solo: soloRun,
      seed: storyLevel?.seed ?? _random.nextInt(1 << 31),
      roomCode: current.code,
      matchType: current.matchType.isEmpty ? 'none' : current.matchType,
      matchLimit: current.matchLimit,
      players: players,
      assignments: assignments,
      hostId: current.hostId,
      level: current.level,
    );
    room = current.copyWith(players: players, started: true, message: '');
    _server?.broadcast({
      't': 'start',
      'config': config.toJson(),
      'host': _hostIp,
      'udpPort': _udpPort,
    });
    notifyListeners();
    _dispatchMatchStart(config, isHost: true, host: _hostIp ?? '', udpPort: _udpPort);
  }

  List<RoomPlayer> _autoPair(List<RoomPlayer> players) {
    final sorted = [...players]..sort((a, b) => a.seat.compareTo(b.seat));
    final result = [...sorted];
    for (var i = 0; i + 1 < result.length; i += 2) {
      final pairId = i ~/ 2;
      result[i] = result[i].copyWith(pair: pairId, role: 'mover');
      result[i + 1] = result[i + 1].copyWith(pair: pairId, role: 'gunner');
    }
    return result;
  }

  List<MatchAssignment> _buildAssignments(GameMode mode, bool solo, List<RoomPlayer> players) {
    final plan = <MatchAssignment>[];
    if (!solo && mode != GameMode.pvp1v1) {
      final byPair = <int, List<RoomPlayer>>{};
      for (final player in players) {
        if (player.pair < 0) continue;
        byPair.putIfAbsent(player.pair, () => []).add(player);
      }
      final ids = byPair.keys.toList()..sort();
      for (final pairId in ids) {
        final members = byPair[pairId]!..sort((a, b) => a.seat.compareTo(b.seat));
        final team = mode == GameMode.pvp2v2 ? members.first.seat ~/ 2 : 0;
        plan.add(MatchAssignment(
          id: plan.length,
          team: team,
          name: members.map((m) => m.name).join(' + '),
          members: members.map((m) => {'peer': m.id, 'role': m.role}).toList(),
        ));
      }
      // An odd phone out keeps a full-control pawn instead of being dropped.
      for (final player in players.where((p) => p.pair < 0)) {
        plan.add(MatchAssignment(
          id: plan.length,
          team: mode == GameMode.pvp2v2 ? player.seat ~/ 2 : 0,
          name: player.name,
          members: [
            {'peer': player.id, 'role': 'full'},
          ],
        ));
      }
      return plan;
    }
    final sorted = [...players]..sort((a, b) => a.seat.compareTo(b.seat));
    for (final player in sorted) {
      final team = switch (mode) {
        GameMode.pvp2v2 => player.seat ~/ 2,
        GameMode.pvp1v1 => player.seat,
        _ => 0,
      };
      plan.add(MatchAssignment(
        id: plan.length,
        team: team,
        name: player.name,
        members: [
          {'peer': player.id, 'role': 'full'},
        ],
      ));
    }
    return plan;
  }

  void hostReturnToLobby() {
    if (room == null || !isHost) return;
    _startDispatched = false;
    room = room!.copyWith(started: false, message: '');
    _server?.broadcast({'t': 'lobby'});
    notifyListeners();
    onReturnToLobby?.call();
  }

  Future<void> leave() async {
    await _leaveInternal();
    notifyListeners();
  }

  Future<void> _quiet(Future<void>? future) async {
    if (future == null) return;
    try {
      await future.timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  Future<void> _leaveInternal({bool keepLan = false, bool keepError = false}) async {
    await _quiet(_clientMessages?.cancel());
    _clientMessages = null;
    await _quiet(_clientClosed?.cancel());
    _clientClosed = null;
    await _quiet(_client?.close());
    _client = null;
    if (_server != null) {
      await _quiet(_lan.stopAdvertising());
      await _quiet(_server?.close());
      _server = null;
    }
    if (!keepLan) {
      await _quiet(_lan.stopDiscovery());
      await _quiet(_lan.unbindWifi());
    }
    room = null;
    myId = null;
    isHost = false;
    _hostIp = null;
    _wsPort = 0;
    _udpPort = 0;
    _pendingStart = null;
    _startDispatched = false;
    _peerTokens.clear();
    _matchToken = null;
    if (!keepError) error = null;
  }

  @override
  void dispose() {
    _clientMessages?.cancel();
    _clientClosed?.cancel();
    _client?.close();
    _server?.close();
    super.dispose();
  }
}

class _PendingStart {
  const _PendingStart({
    required this.config,
    required this.isHost,
    required this.host,
    required this.udpPort,
  });

  final MatchConfig config;
  final bool isHost;
  final String host;
  final int udpPort;
}

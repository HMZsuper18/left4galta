import 'game_mode.dart';

class RoomPlayer {
  const RoomPlayer({
    required this.id,
    required this.name,
    required this.seat,
    required this.pair,
    required this.role,
    required this.ready,
  });

  final int id;
  final String name;
  final int seat;
  final int pair;
  final String role;
  final bool ready;

  RoomPlayer copyWith({String? name, int? seat, int? pair, String? role, bool? ready}) {
    return RoomPlayer(
      id: id,
      name: name ?? this.name,
      seat: seat ?? this.seat,
      pair: pair ?? this.pair,
      role: role ?? this.role,
      ready: ready ?? this.ready,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'seat': seat,
        'pair': pair,
        'role': role,
        'ready': ready,
      };

  factory RoomPlayer.fromJson(Map<String, dynamic> json) => RoomPlayer(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String? ?? 'لاعب',
        seat: (json['seat'] as num?)?.toInt() ?? -1,
        pair: (json['pair'] as num?)?.toInt() ?? -1,
        role: json['role'] as String? ?? 'full',
        ready: json['ready'] as bool? ?? false,
      );
}

class RoomSnapshot {
  const RoomSnapshot({
    required this.code,
    required this.hostId,
    required this.mode,
    required this.solo,
    required this.matchType,
    required this.matchLimit,
    required this.players,
    this.level = 0,
    this.started = false,
    this.message = '',
  });

  final String code;
  final int hostId;
  final GameMode mode;
  final bool solo;
  final String matchType;
  final int matchLimit;
  final List<RoomPlayer> players;
  final int level;
  final bool started;
  final String message;

  int get requiredPlayers => mode.requiredPlayers;
  bool get isPvp => mode.isPvp;

  RoomSnapshot copyWith({
    GameMode? mode,
    bool? solo,
    String? matchType,
    int? matchLimit,
    List<RoomPlayer>? players,
    int? level,
    bool? started,
    String? message,
    int? hostId,
  }) {
    return RoomSnapshot(
      code: code,
      hostId: hostId ?? this.hostId,
      mode: mode ?? this.mode,
      solo: solo ?? this.solo,
      matchType: matchType ?? this.matchType,
      matchLimit: matchLimit ?? this.matchLimit,
      players: players ?? this.players,
      level: level ?? this.level,
      started: started ?? this.started,
      message: message ?? this.message,
    );
  }

  Map<String, dynamic> toJson() => {
        'code': code,
        'hostId': hostId,
        'mode': mode.wire,
        'solo': solo,
        'matchType': matchType,
        'matchLimit': matchLimit,
        'players': players.map((p) => p.toJson()).toList(),
        'level': level,
        'started': started,
        'message': message,
      };

  factory RoomSnapshot.fromJson(Map<String, dynamic> json) => RoomSnapshot(
        code: json['code'] as String? ?? '----',
        hostId: (json['hostId'] as num?)?.toInt() ?? 1,
        mode: GameMode.fromWire(json['mode'] as String? ?? 'story2'),
        solo: json['solo'] as bool? ?? true,
        matchType: json['matchType'] as String? ?? '',
        matchLimit: (json['matchLimit'] as num?)?.toInt() ?? 0,
        players: (json['players'] as List? ?? const [])
            .map((p) => RoomPlayer.fromJson((p as Map).cast<String, dynamic>()))
            .toList(),
        level: (json['level'] as num?)?.toInt() ?? 0,
        started: json['started'] as bool? ?? false,
        message: json['message'] as String? ?? '',
      );

  static RoomSnapshot initial({required String code, required String hostName}) {
    return RoomSnapshot(
      code: code,
      hostId: 1,
      mode: GameMode.story2,
      solo: true,
      matchType: '',
      matchLimit: 0,
      players: [
        RoomPlayer(id: 1, name: hostName, seat: 0, pair: -1, role: 'full', ready: true),
      ],
    );
  }
}

import 'game_mode.dart';
import 'room.dart';

class MatchAssignment {
  const MatchAssignment({
    required this.id,
    required this.team,
    required this.name,
    required this.members,
  });

  final int id;
  final int team;
  final String name;
  final List<Map<String, dynamic>> members;

  Map<String, dynamic> toJson() => {
        'id': id,
        'team': team,
        'name': name,
        'members': members,
      };

  factory MatchAssignment.fromJson(Map<String, dynamic> json) => MatchAssignment(
        id: (json['id'] as num).toInt(),
        team: (json['team'] as num).toInt(),
        name: json['name'] as String? ?? 'لاعب',
        members: (json['members'] as List? ?? const []).map((m) => (m as Map).cast<String, dynamic>()).toList(),
      );
}

class MatchConfig {
  const MatchConfig({
    required this.mode,
    required this.solo,
    required this.seed,
    required this.roomCode,
    required this.matchType,
    required this.matchLimit,
    required this.players,
    required this.assignments,
    required this.hostId,
    this.level = 0,
  });

  final GameMode mode;
  final bool solo;
  final int seed;
  final String roomCode;
  final String matchType;
  final int matchLimit;
  final List<RoomPlayer> players;
  final List<MatchAssignment> assignments;
  final int hostId;
  final int level;

  Map<String, dynamic> toJson() => {
        'mode': mode.wire,
        'solo': solo,
        'seed': seed,
        'roomCode': roomCode,
        'matchType': matchType,
        'matchLimit': matchLimit,
        'players': players.map((p) => p.toJson()).toList(),
        'assignments': assignments.map((a) => a.toJson()).toList(),
        'hostId': hostId,
        'level': level,
      };

  factory MatchConfig.fromJson(Map<String, dynamic> json) => MatchConfig(
        mode: GameMode.fromWire(json['mode'] as String? ?? 'story2'),
        solo: json['solo'] as bool? ?? true,
        seed: (json['seed'] as num).toInt(),
        roomCode: json['roomCode'] as String? ?? '',
        matchType: json['matchType'] as String? ?? '',
        matchLimit: (json['matchLimit'] as num?)?.toInt() ?? 0,
        players: (json['players'] as List? ?? const [])
            .map((p) => RoomPlayer.fromJson((p as Map).cast<String, dynamic>()))
            .toList(),
        assignments: (json['assignments'] as List? ?? const [])
            .map((a) => MatchAssignment.fromJson((a as Map).cast<String, dynamic>()))
            .toList(),
        hostId: (json['hostId'] as num?)?.toInt() ?? 1,
        level: (json['level'] as num?)?.toInt() ?? 0,
      );

  MatchConfig copyWith({int? level, int? seed}) => MatchConfig(
        mode: mode,
        solo: solo,
        seed: seed ?? this.seed,
        roomCode: roomCode,
        matchType: matchType,
        matchLimit: matchLimit,
        players: players,
        assignments: assignments,
        hostId: hostId,
        level: level ?? this.level,
      );
}

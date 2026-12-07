class DiscoveredRoom {
  const DiscoveredRoom({
    required this.name,
    required this.host,
    required this.port,
    required this.code,
  });

  final String name;
  final String host;
  final int port;
  final String code;

  String get key => '$host:$port:$code';

  factory DiscoveredRoom.fromMap(Map<dynamic, dynamic> map) => DiscoveredRoom(
        name: map['name'] as String? ?? 'Left 4 Galta',
        host: map['host'] as String,
        port: (map['port'] as num).toInt(),
        code: map['code'] as String,
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'host': host,
        'port': port,
        'code': code,
      };
}

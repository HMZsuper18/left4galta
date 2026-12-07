import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

class LobbyServer {
  HttpServer? _server;
  final Map<int, WebSocket> _clients = {};
  final Map<int, String> _tokens = {};
  final _random = Random.secure();
  int _nextId = 2;
  int port = 0;

  /// Per-connection secret used to authenticate UDP match packets.
  String tokenFor(int peerId) => _tokens[peerId] ?? '';

  String _newToken() {
    return List.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  void Function(int peerId, Map<String, dynamic> message)? onMessage;
  void Function(int peerId)? onDisconnect;

  Future<int> start({int preferredPort = 4243, int attempts = 10}) async {
    HttpServer? server;
    for (var i = 0; i < attempts; i++) {
      try {
        server = await HttpServer.bind(InternetAddress.anyIPv4, preferredPort + i, shared: false);
        port = server.port;
        break;
      } on SocketException {
        continue;
      }
    }
    if (server == null) {
      throw StateError('No free lobby port');
    }
    _server = server;
    server.listen(_handleRequest);
    return port;
  }

  Future<void> _handleRequest(HttpRequest request) async {
    if (request.uri.path != '/ws' || !WebSocketTransformer.isUpgradeRequest(request)) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    final socket = await WebSocketTransformer.upgrade(request);
    final id = _nextId++;
    _clients[id] = socket;
    _tokens[id] = _newToken();
    socket.listen(
      (raw) {
        final map = _decode(raw);
        if (map != null) onMessage?.call(id, map);
      },
      onDone: () {
        _clients.remove(id);
        _tokens.remove(id);
        onDisconnect?.call(id);
      },
      onError: (_) {
        _clients.remove(id);
        _tokens.remove(id);
        onDisconnect?.call(id);
      },
      cancelOnError: true,
    );
  }

  Map<String, dynamic>? _decode(dynamic raw) {
    try {
      final value = jsonDecode(raw as String);
      if (value is Map) return value.cast<String, dynamic>();
    } catch (_) {}
    return null;
  }

  void send(int peerId, Map<String, dynamic> message) {
    final socket = _clients[peerId];
    if (socket == null) return;
    try {
      socket.add(jsonEncode(message));
    } catch (_) {}
  }

  void broadcast(Map<String, dynamic> message) {
    final data = jsonEncode(message);
    for (final socket in _clients.values.toList(growable: false)) {
      try {
        socket.add(data);
      } catch (_) {}
    }
  }

  void closePeer(int peerId) {
    _clients.remove(peerId)?.close();
    _tokens.remove(peerId);
  }

  Future<void> close() async {
    for (final socket in _clients.values.toList(growable: false)) {
      try {
        await socket.close().timeout(const Duration(seconds: 1));
      } catch (_) {}
    }
    _clients.clear();
    _tokens.clear();
    try {
      await _server?.close(force: true).timeout(const Duration(seconds: 2));
    } catch (_) {}
    _server = null;
  }
}

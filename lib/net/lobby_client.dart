import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';

class LobbyClient {
  WebSocketChannel? _channel;
  final _messages = StreamController<Map<String, dynamic>>();
  final _closed = StreamController<void>();

  Stream<Map<String, dynamic>> get messages => _messages.stream;
  Stream<void> get closed => _closed.stream;

  Future<void> connect({required String host, required int port}) async {
    final channel = WebSocketChannel.connect(Uri.parse('ws://$host:$port/ws'));
    _channel = channel;
    try {
      await channel.ready.timeout(const Duration(seconds: 6));
    } catch (_) {
      try {
        await channel.sink.close().timeout(const Duration(seconds: 2));
      } catch (_) {}
      rethrow;
    }
    channel.stream.listen(
      (raw) {
        try {
          final value = jsonDecode(raw as String);
          if (value is Map && !_messages.isClosed) {
            _messages.add(value.cast<String, dynamic>());
          }
        } catch (_) {}
      },
      onError: (Object error) {
        if (!_messages.isClosed) {
          _messages.add({'t': 'error', 'message': 'تعذر الاتصال بالغرفة'});
        }
        if (!_closed.isClosed) _closed.add(null);
      },
      onDone: () {
        if (!_closed.isClosed) _closed.add(null);
      },
      cancelOnError: true,
    );
  }

  void send(Map<String, dynamic> message) {
    try {
      _channel?.sink.add(jsonEncode(message));
    } catch (_) {}
  }

  Future<void> close() async {
    final channel = _channel;
    _channel = null;
    try {
      await channel?.sink.close().timeout(const Duration(seconds: 2));
    } catch (_) {}
    if (!_messages.isClosed) await _messages.close();
    if (!_closed.isClosed) await _closed.close();
  }
}

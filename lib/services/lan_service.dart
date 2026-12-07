import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import '../models/discovered_room.dart';

class LanService {
  bool get _android => Platform.isAndroid;
  static const _method = MethodChannel('com.left4galta/lan');
  static const _events = EventChannel('com.left4galta/lan_discovery');
  StreamSubscription? _sub;
  final _rooms = <String, DiscoveredRoom>{};
  final _controller = StreamController<List<DiscoveredRoom>>.broadcast();

  Stream<List<DiscoveredRoom>> get rooms => _controller.stream;
  List<DiscoveredRoom> get currentRooms => _rooms.values.toList(growable: false);

  Future<T?> _invoke<T>(String method, [Map<String, dynamic>? args]) async {
    try {
      return await _method.invokeMethod<T>(method, args).timeout(const Duration(seconds: 6));
    } catch (_) {
      return null;
    }
  }

  Future<String?> localIp() async {
    if (_android) return _invoke<String>('localIp');
    final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
    String? pick(NetworkInterface interface) {
      for (final address in interface.addresses) {
        final parts = address.address.split('.').map(int.tryParse).toList();
        if (parts.length != 4 || parts.contains(null)) continue;
        if (address.isLoopback || address.isLinkLocal) continue;
        if (parts[0] == 100 && parts[1]! >= 64 && parts[1]! <= 127) continue;
        return address.address;
      }
      return null;
    }

    for (final interface in interfaces) {
      final name = interface.name.toLowerCase();
      if (name.startsWith('wlan') || name.startsWith('ap') || name.startsWith('swlan') || name.startsWith('eth') || name.startsWith('en') || name.startsWith('wl')) {
        final address = pick(interface);
        if (address != null) return address;
      }
    }
    for (final interface in interfaces) {
      final address = pick(interface);
      if (address != null) return address;
    }
    return null;
  }

  Future<bool> bindWifi() async {
    if (!_android) return true;
    return await _invoke<bool>('bindWifi') ?? false;
  }

  Future<void> unbindWifi() async {
    if (!_android) return;
    await _invoke<void>('unbindWifi');
  }

  Future<bool> ensureLocalNetworkPermission() async {
    if (!_android) return true;
    final has = await _invoke<bool>('hasLocalNetworkPermission') ?? true;
    if (has) return true;
    return await _invoke<bool>('requestLocalNetworkPermission') ?? false;
  }

  Future<bool> startAdvertising({required String code, required int port, required String name}) async {
    if (!_android) return true;
    return await _invoke<bool>('startAdvertising', {
          'code': code,
          'port': port,
          'name': name,
        }) ??
        false;
  }

  Future<void> stopAdvertising() async {
    if (!_android) return;
    await _invoke<void>('stopAdvertising');
  }

  Future<void> startDiscovery() async {
    if (!_android) return;
    _sub ??= _events.receiveBroadcastStream().listen((event) {
      if (event is! Map) return;
      final room = DiscoveredRoom.fromMap(event);
      _rooms[room.key] = room;
      _controller.add(currentRooms);
    });
    await _invoke<void>('startDiscovery');
  }

  Future<void> stopDiscovery() async {
    if (!_android) return;
    await _invoke<void>('stopDiscovery');
    await _sub?.cancel();
    _sub = null;
    _rooms.clear();
    _controller.add(const []);
  }

  void dispose() {
    _sub?.cancel();
    _controller.close();
  }
}

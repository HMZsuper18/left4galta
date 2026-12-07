import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/discovered_room.dart';
import '../../services/room_controller.dart';
import '../../theme/app_background.dart';
import '../../theme/app_colors.dart';
import '../widgets/chip_badge.dart';
import '../widgets/game_button.dart';
import '../widgets/panel_card.dart';
import 'lobby_screen.dart';
import 'qr_scanner_screen.dart';

class JoinScreen extends StatefulWidget {
  const JoinScreen({super.key});

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  final _code = TextEditingController();
  final _address = TextEditingController();
  bool _busy = false;
  bool _startedDiscovery = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_startedDiscovery) {
      _startedDiscovery = true;
      context.read<RoomController>().startDiscovery();
    }
  }

  @override
  void dispose() {
    context.read<RoomController>().stopDiscovery();
    _code.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _joinDiscovered(DiscoveredRoom room) async {
    setState(() => _busy = true);
    final controller = context.read<RoomController>();
    try {
      await controller.joinRoom(room).timeout(const Duration(seconds: 20));
    } catch (_) {}
    if (!mounted) return;
    setState(() => _busy = false);
    _finish(controller);
  }

  Future<void> _joinCode() async {
    setState(() => _busy = true);
    final controller = context.read<RoomController>();
    try {
      await controller.joinByCode(_code.text).timeout(const Duration(seconds: 25));
    } catch (_) {}
    if (!mounted) return;
    setState(() => _busy = false);
    _finish(controller);
  }

  Future<void> _joinManual() async {
    final raw = _address.text.trim();
    final code = _code.text.trim();
    final match = RegExp(r'^([^:\s]+):(\d{2,5})$').firstMatch(raw);
    if (match == null) {
      _toast('اكتب العنوان زي 192.168.1.5:4243');
      return;
    }
    setState(() => _busy = true);
    final controller = context.read<RoomController>();
    try {
      await controller.joinManual(
        host: match.group(1)!,
        port: int.parse(match.group(2)!),
        code: code,
      ).timeout(const Duration(seconds: 15));
    } catch (_) {}
    if (!mounted) return;
    setState(() => _busy = false);
    _finish(controller);
  }

  Future<void> _scan() async {
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const QrScannerScreen()),
    );
    if (!mounted || raw == null) return;
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.scheme != 'l4g' || uri.host != 'join') {
      _toast('رمز QR غير صالح');
      return;
    }
    final host = uri.queryParameters['ip'];
    final port = int.tryParse(uri.queryParameters['port'] ?? '');
    final code = uri.queryParameters['code'];
    if (host == null || port == null || code == null) {
      _toast('رمز QR غير صالح');
      return;
    }
    _code.text = code;
    setState(() => _busy = true);
    final controller = context.read<RoomController>();
    try {
      await controller.joinManual(host: host, port: port, code: code).timeout(const Duration(seconds: 15));
    } catch (_) {}
    if (!mounted) return;
    setState(() => _busy = false);
    _finish(controller);
  }

  void _finish(RoomController controller) {
    if (controller.room != null) {
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const LobbyScreen()));
    } else {
      _toast(controller.error ?? 'تعذر الاتصال. تأكد أن الجهازين على نفس الشبكة');
    }
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RoomController>();
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          minimum: const EdgeInsets.all(18),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton.filledTonal(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_rounded),
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.tealDeep,
                      foregroundColor: AppColors.cream,
                      side: const BorderSide(color: AppColors.border, width: 2),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text('الانضمام لغرفة', style: Theme.of(context).textTheme.headlineLarge),
                  const Spacer(),
                  if (_busy) const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3)),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: PanelCard(
                        color: AppColors.tealDeep,
                        borderColor: AppColors.border,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.radar_rounded, color: AppColors.mint),
                                SizedBox(width: 8),
                                Text('الغرف القريبة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 20, color: AppColors.cream)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Expanded(
                              child: StreamBuilder<List<DiscoveredRoom>>(
                                stream: controller.discoveredRooms,
                                initialData: controller.currentRooms,
                                builder: (context, snapshot) {
                                  final rooms = snapshot.data ?? const <DiscoveredRoom>[];
                                  if (rooms.isEmpty) {
                                    return Center(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const CircularProgressIndicator(color: AppColors.mint),
                                          const SizedBox(height: 10),
                                          Text(
                                            'بندور على غرف على نفس الشبكة...',
                                            style: TextStyle(fontFamily: 'Cairo', fontSize: 13, color: AppColors.cream.withValues(alpha: .7)),
                                          ),
                                        ],
                                      ),
                                    );
                                  }
                                  return ListView.separated(
                                    itemCount: rooms.length,
                                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                                    itemBuilder: (context, i) {
                                      final room = rooms[i];
                                      return _RoomTile(room: room, onTap: _busy ? null : () => _joinDiscovered(room));
                                    },
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 360,
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            PanelCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text('كود الغرفة', style: Theme.of(context).textTheme.titleLarge),
                                  const SizedBox(height: 4),
                                  TextField(
                                    controller: _code,
                                    keyboardType: TextInputType.number,
                                    maxLength: 4,
                                    textAlign: TextAlign.center,
                                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 32, letterSpacing: 10, color: AppColors.cream),
                                    decoration: const InputDecoration(hintText: '• • • •', counterText: ''),
                                    onSubmitted: (_) => _joinCode(),
                                  ),
                                  const SizedBox(height: 8),
                                  GameButton(label: 'انضم', icon: Icons.login_rounded, onPressed: _busy ? null : _joinCode),
                                  const SizedBox(height: 8),
                                  GameButton(
                                    label: 'امسح QR',
                                    icon: Icons.qr_code_scanner_rounded,
                                    style: GameButtonStyle.secondary,
                                    onPressed: _busy ? null : _scan,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            PanelCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text('عنوان يدوي', style: Theme.of(context).textTheme.titleLarge),
                                  const SizedBox(height: 4),
                                  TextField(
                                    controller: _address,
                                    keyboardType: TextInputType.url,
                                    textInputAction: TextInputAction.go,
                                    onSubmitted: (_) => _joinManual(),
                                    decoration: const InputDecoration(hintText: '192.168.1.5:4243'),
                                    textDirection: TextDirection.ltr,
                                    style: const TextStyle(fontFamily: 'Cairo', color: AppColors.cream),
                                  ),
                                  const SizedBox(height: 8),
                                  GameButton(
                                    label: 'اتصال',
                                    icon: Icons.wifi_tethering_rounded,
                                    style: GameButtonStyle.ghost,
                                    onPressed: _busy ? null : _joinManual,
                                  ),
                                ],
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
          ),
        ),
      ),
    );
  }
}

class _RoomTile extends StatelessWidget {
  const _RoomTile({required this.room, required this.onTap});

  final DiscoveredRoom room;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.teal,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              const Icon(Icons.wifi_rounded, color: AppColors.mint),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(room.name, style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.cream)),
                    Text('${room.host}:${room.port}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, color: AppColors.muted)),
                  ],
                ),
              ),
              ChipBadge(label: room.code, color: AppColors.yellow, fill: const Color(0x33061E26)),
              const SizedBox(width: 6),
              const Icon(Icons.arrow_back_ios_new_rounded, size: 16, color: AppColors.cream),
            ],
          ),
        ),
      ),
    );
  }
}

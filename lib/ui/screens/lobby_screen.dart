import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../models/game_mode.dart';
import '../../models/room.dart';
import '../../services/room_controller.dart';
import '../../services/story_levels.dart';
import '../../theme/app_background.dart';
import '../../theme/app_colors.dart';
import '../widgets/chip_badge.dart';
import '../widgets/game_button.dart';
import '../widgets/panel_card.dart';
import 'game_screen.dart';

class LobbyScreen extends StatefulWidget {
  const LobbyScreen({super.key});

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  bool _wired = false;
  bool _openingGame = false;
  int? _selectedPlayer;
  MatchStartCallback? _startHandler;
  RoomController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_wired) return;
    _wired = true;
    final controller = context.read<RoomController>();
    _controller = controller;
    _startHandler = (config, {required isHost, required host, required udpPort}) {
      if (!mounted || _openingGame) return;
      _openingGame = true;
      void go() {
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => GameScreen(config: config, isHost: isHost, host: host, udpPort: udpPort, localId: controller.myId ?? 1),
          ),
        );
      }

      final phase = SchedulerBinding.instance.schedulerPhase;
      if (phase == SchedulerPhase.persistentCallbacks || phase == SchedulerPhase.midFrameMicrotasks) {
        WidgetsBinding.instance.addPostFrameCallback((_) => go());
      } else {
        go();
      }
    };
    controller.setMatchStartHandler(_startHandler);
  }

  @override
  void dispose() {
    final handler = _startHandler;
    if (handler != null) _controller?.clearMatchStartHandler(handler);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RoomController>();
    final room = controller.room;
    if (room == null) {
      return const Scaffold(body: AppBackground(child: Center(child: CircularProgressIndicator())));
    }
    final textScale = MediaQuery.textScalerOf(context).scale(12) / 12;
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          minimum: const EdgeInsets.all(16),
          child: LayoutBuilder(builder: (context, constraints) {
            final compact = constraints.maxWidth < 760 || textScale > 1.3;
            final seats = _SeatsCard(
              room: room,
              controller: controller,
              selected: _selectedPlayer,
              onSelect: (id) => setState(() => _selectedPlayer = id),
            );
            final sidebar = _Sidebar(room: room, controller: controller);
            final header = _Header(room: room, controller: controller);
            if (compact) {
              // Small screens and large system text scroll the whole lobby
              // instead of squeezing two fixed columns.
              return SingleChildScrollView(
                child: Column(
                  children: [
                    header,
                    const SizedBox(height: 10),
                    SizedBox(height: 300 * textScale.clamp(1.0, 1.4), child: seats),
                    const SizedBox(height: 12),
                    SizedBox(height: 340 * textScale.clamp(1.0, 1.4), child: sidebar),
                  ],
                ),
              );
            }
            return Column(
              children: [
                header,
                const SizedBox(height: 10),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(child: seats),
                      const SizedBox(width: 12),
                      SizedBox(width: 360, child: sidebar),
                    ],
                  ),
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.room, required this.controller});

  final RoomSnapshot room;
  final RoomController controller;

  @override
  Widget build(BuildContext context) {
    return PanelCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          IconButton.filledTonal(
            tooltip: 'خروج',
            onPressed: () async {
              await controller.leave();
              if (context.mounted) Navigator.pop(context);
            },
            icon: const Icon(Icons.logout_rounded),
            style: IconButton.styleFrom(
              backgroundColor: AppColors.teal,
              foregroundColor: AppColors.cream,
              side: const BorderSide(color: AppColors.border, width: 2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text('غرفة الانتظار', style: Theme.of(context).textTheme.displayMedium?.copyWith(fontSize: 22)),
                    if (MediaQuery.sizeOf(context).width >= 760)
                      const ChipBadge(label: 'شبكة محلية', color: AppColors.mint, icon: Icons.wifi_rounded),
                    ChipBadge(label: '\u2066${room.players.length} / ${room.requiredPlayers}\u2069', color: AppColors.orange),
                    if (controller.soloScaled)
                      const ChipBadge(label: 'لاعب واحد — صعوبة معدّلة', color: AppColors.yellow, icon: Icons.person_rounded),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(room.mode.label, style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.mutedOnCard)),
                    Text('• ${room.solo ? 'فردي' : 'ثنائي'}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, color: AppColors.mutedOnCard)),
                    if (room.level > 0 && !room.isPvp)
                      Text(
                        '• المرحلة ${room.level}${StoryLevels.byIndex(room.mode, room.level) != null ? ' — ${StoryLevels.byIndex(room.mode, room.level)!.title}' : ''}',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, color: AppColors.yellow),
                      ),
                    if (room.isPvp && room.matchType.isNotEmpty)
                      Text('• ${room.matchType == 'time' ? '${room.matchLimit ~/ 60} دقائق' : '${room.matchLimit} قتلة'}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, color: AppColors.mutedOnCard)),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        'كود الغرفة  ${room.code}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 22, color: AppColors.orange),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'نسخ',
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: room.code));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نسخ كود الغرفة')));
                        }
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (controller.isHost && controller.hostIp.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.yellow, width: 3),
              ),
              child: QrImageView(
                data: 'l4g://join?ip=${controller.hostIp}&port=${controller.wsPort}&code=${room.code}',
                size: MediaQuery.sizeOf(context).width < 760 ? 76 : 94,
                backgroundColor: Colors.white,
                padding: EdgeInsets.zero,
              ),
            ),
        ],
      ),
    );
  }
}

class _SeatsCard extends StatelessWidget {
  const _SeatsCard({required this.room, required this.controller, required this.selected, required this.onSelect});

  final RoomSnapshot room;
  final RoomController controller;
  final int? selected;
  final ValueChanged<int?> onSelect;

  @override
  Widget build(BuildContext context) {
    final seats = List.generate(room.requiredPlayers, (i) => i);
    return PanelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.groups_rounded, color: AppColors.cream, size: 22),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'اللاعبون',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 18),
                ),
              ),
              if (MediaQuery.sizeOf(context).width >= 760)
                const ChipBadge(label: 'اختار لاعب ثم مقعد لنقله', color: AppColors.mutedOnCard),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: LayoutBuilder(builder: (context, seatConstraints) {
              // Fixed 76 dp rows: the seat card needs its avatar and three text
              // lines, and an aspect ratio cannot guarantee that at 236 dp.
              final columns = seatConstraints.maxWidth < 340 ? 1 : 2;
              final scaler = MediaQuery.textScalerOf(context).scale(12) / 12;
              final rowHeight = 86 * scaler.clamp(1.0, 2.0);
              return GridView.count(
              crossAxisCount: columns,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: seatConstraints.maxWidth / columns / rowHeight,
              children: [
                for (final seat in seats)
                  _SeatCard(
                    room: room,
                    seat: seat,
                    player: room.players.where((p) => p.seat == seat).firstOrNull,
                    selected: selected,
                    hostControls: controller.isHost,
                    onTap: () {
                      if (!controller.isHost) return;
                      final occupant = room.players.where((p) => p.seat == seat).firstOrNull;
                      if (selected != null) {
                        controller.movePlayer(selected!, seat);
                        onSelect(null);
                      } else if (occupant != null && occupant.id != room.hostId) {
                        onSelect(occupant.id);
                      }
                    },
                  ),
              ],
              );
            }),
          ),
          const SizedBox(height: 8),
          Text(
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            controller.isHost
                ? (controller.startError.isNotEmpty
                    ? controller.startError
                    : controller.soloScaled
                        ? 'صعوبة معدّلة للاعب واحد'
                        : room.message.isEmpty
                            ? 'كل اللاعبين جاهزين'
                            : room.message)
                : 'بانتظار المضيف...',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w700,
              fontSize: 12,
              color: controller.isHost && controller.startError.isEmpty ? AppColors.green : AppColors.dangerText,
            ),
          ),
        ],
      ),
    );
  }
}

class _SeatCard extends StatelessWidget {
  const _SeatCard({
    required this.room,
    required this.seat,
    required this.player,
    required this.selected,
    required this.hostControls,
    required this.onTap,
  });

  final RoomSnapshot room;
  final int seat;
  final RoomPlayer? player;
  final int? selected;
  final bool hostControls;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final occupied = player != null;
    final isHost = player?.id == room.hostId;
    final isSelected = occupied && selected == player!.id;
    return Material(
      color: isHost ? AppColors.surfaceAlt : AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: hostControls ? onTap : null,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isSelected ? AppColors.orange : isHost ? AppColors.yellow : AppColors.cream,
              width: isSelected ? 3 : 2,
            ),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 27,
                backgroundColor: AppColors.teal,
                backgroundImage: occupied ? AssetImage('assets/ui/avatars/player_${seat % 4}.png') : null,
                child: occupied ? null : const Icon(Icons.person_outline_rounded, color: AppColors.muted),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'مقعد ${seat + 1}',
                      style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w600, fontSize: 11, color: AppColors.mutedOnCard),
                    ),
                    Text(
                      occupied ? player!.name : '— فاضي —',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 16, color: AppColors.cream),
                    ),
                    Text(
                      occupied ? (player!.pair >= 0 ? 'زوج ${player!.pair + 1} • ${player!.role == 'mover' ? 'تحريك' : player!.role == 'gunner' ? 'تصويب' : 'كامل'}' : (isHost ? 'المضيف • جاهز' : 'جاهز')) : 'بانتظار لاعب',
                      style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700, fontSize: 11, color: isHost ? AppColors.orangeDark : AppColors.mutedOnCream),
                    ),
                  ],
                ),
              ),
              if (room.mode == GameMode.pvp2v2)
                ChipBadge(label: seat < 2 ? 'فريق أ' : 'فريق ب', color: seat < 2 ? AppColors.blue : AppColors.red),
            ],
          ),
        ),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.room, required this.controller});

  final RoomSnapshot room;
  final RoomController controller;

  @override
  Widget build(BuildContext context) {
    return PanelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
          Text('تفاصيل المباراة', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 18)),
          const SizedBox(height: 8),
          if (controller.isHost) ...[
            DropdownButtonFormField<GameMode>(
              initialValue: room.mode,
              decoration: const InputDecoration(labelText: 'النمط'),
              items: [
                for (final mode in GameMode.values)
                  DropdownMenuItem(value: mode, child: Text(mode.label, style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700))),
              ],
              onChanged: (mode) {
                if (mode != null) controller.setMode(mode);
              },
            ),
            const SizedBox(height: 8),
            if (room.mode != GameMode.pvp1v1)
              Row(
                children: [
                  const Text('اللاعبون', style: TextStyle(fontFamily: 'Cairo', fontSize: 13, color: AppColors.mutedOnCard)),
                  const Spacer(),
                  _Toggle(label: 'فردي', selected: room.solo, onTap: () => controller.setSolo(true)),
                  const SizedBox(width: 6),
                  _Toggle(label: 'ثنائي', selected: !room.solo, onTap: () => controller.setSolo(false)),
                ],
              ),
            if (room.isPvp) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: room.matchType.isEmpty ? null : room.matchType,
                decoration: const InputDecoration(labelText: 'نوع المباراة'),
                items: const [
                  DropdownMenuItem(value: 'time', child: Text('وقت', style: TextStyle(fontFamily: 'Cairo'))),
                  DropdownMenuItem(value: 'kills', child: Text('قتل', style: TextStyle(fontFamily: 'Cairo'))),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  controller.setMatchRule(value, value == 'time' ? 180 : 10);
                },
              ),
              if (room.matchType.isNotEmpty)
                DropdownButtonFormField<int>(
                  initialValue: room.matchLimit == 0 ? null : room.matchLimit,
                  decoration: const InputDecoration(labelText: 'الحد'),
                  items: room.matchType == 'time'
                      ? const [
                          DropdownMenuItem(value: 180, child: Text('٣ دقائق', style: TextStyle(fontFamily: 'Cairo'))),
                          DropdownMenuItem(value: 300, child: Text('٥ دقائق', style: TextStyle(fontFamily: 'Cairo'))),
                          DropdownMenuItem(value: 600, child: Text('١٠ دقائق', style: TextStyle(fontFamily: 'Cairo'))),
                        ]
                      : const [
                          DropdownMenuItem(value: 10, child: Text('١٠', style: TextStyle(fontFamily: 'Cairo'))),
                          DropdownMenuItem(value: 20, child: Text('٢٠', style: TextStyle(fontFamily: 'Cairo'))),
                          DropdownMenuItem(value: 30, child: Text('٣٠', style: TextStyle(fontFamily: 'Cairo'))),
                        ],
                  onChanged: (value) {
                    if (value != null) controller.setMatchRule(room.matchType, value);
                  },
                ),
            ],
          ] else
            const Text(
              'المضيف هو اللي بيظبط النمط والمقاعد وبيبدأ المباراة.',
              style: TextStyle(fontFamily: 'Cairo', fontSize: 13, color: AppColors.mutedOnCard),
            ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Start/exit stay pinned: they are the reason to be on this screen.
          if (controller.isHost)
            GameButton(
              label: controller.startError.isNotEmpty
                  ? 'بانتظار اللاعبين'
                  : controller.soloScaled
                      ? 'ابدأ المباراة — فردي'
                      : 'ابدأ المباراة',
              icon: Icons.play_arrow_rounded,
              onPressed: controller.startError.isEmpty ? controller.startMatch : null,
            )
          else
            const GameButton(label: 'بانتظار المضيف', icon: Icons.hourglass_top_rounded, onPressed: null),
          const SizedBox(height: 8),
          GameButton(
            label: 'خروج للقائمة',
            icon: Icons.logout_rounded,
            style: GameButtonStyle.ghost,
            height: 48,
            onPressed: () async {
              await controller.leave();
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.yellow : AppColors.creamAlt,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.border, width: 2),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
            fontSize: 13,
            color: selected ? AppColors.ink : AppColors.mutedOnCream,
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/game_mode.dart';
import '../../services/room_controller.dart';
import '../../theme/app_background.dart';
import '../../theme/app_colors.dart';
import '../widgets/action_card.dart';
import '../widgets/panel_card.dart';
import 'join_screen.dart';
import 'lobby_screen.dart';
import 'settings_screen.dart';
import 'level_select_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _solo = true;
  bool _starting = false;

  Future<void> _pickMode() async {
    final mode = await showModalBottomSheet<GameMode>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ModePicker(),
    );
    if (mode == null || !mounted) return;
    if (mode == GameMode.story2 || mode == GameMode.story4) {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => LevelSelectScreen(mode: mode)));
      return;
    }
    setState(() => _starting = true);
    final controller = context.read<RoomController>();
    try {
      await controller.hostRoom(mode: mode, solo: _solo).timeout(const Duration(seconds: 22));
    } catch (_) {}
    if (!mounted) return;
    setState(() => _starting = false);
    if (controller.room != null) {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LobbyScreen()));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(controller.error ?? 'تعذر فتح الغرفة')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          AppBackground(
            child: SafeArea(
              minimum: const EdgeInsets.all(16),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // 640x360 landscape phones get a tighter header and shorter
                  // cards; if even that will not fit, the list scrolls instead
                  // of clipping the third action.
                  final narrow = constraints.maxWidth < 700;
                  final tight = constraints.maxHeight < 420;
                  final cardHeight = tight ? 64.0 : 100.0;
                  final gap = tight ? 10.0 : 14.0;
                  final cards = Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ActionCard(
                        title: 'إنشاء غرفة',
                        subtitle: 'اختر النمط وافتح غرفة جديدة',
                        icon: Icons.add_rounded,
                        accent: AppColors.orange,
                        height: cardHeight,
                        onTap: _starting ? () {} : _pickMode,
                      ),
                      SizedBox(height: gap),
                      ActionCard(
                        title: 'الانضمام لغرفة',
                        subtitle: 'كود أو QR أو عنوان IP',
                        icon: Icons.login_rounded,
                        accent: AppColors.blue,
                        height: cardHeight,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const JoinScreen()),
                        ),
                      ),
                      SizedBox(height: gap),
                      ActionCard(
                        title: 'الإعدادات',
                        subtitle: 'الصوت والحساسية والتحكم',
                        icon: Icons.settings_rounded,
                        accent: AppColors.teal,
                        height: cardHeight,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const SettingsScreen()),
                        ),
                      ),
                    ],
                  );
                  return Column(
                    children: [
                      _Header(
                        solo: _solo,
                        compact: narrow || tight,
                        onSolo: (value) => setState(() => _solo = value),
                      ),
                      Expanded(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 620),
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: cards,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          if (_starting)
            const Positioned.fill(
              child: ColoredBox(
                color: Color(0x66000000),
                child: Center(
                  child: SizedBox(
                    width: 54,
                    height: 54,
                    child: CircularProgressIndicator(strokeWidth: 4),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

}

class _Header extends StatelessWidget {
  const _Header({required this.solo, required this.compact, required this.onSolo});

  final bool solo;
  final bool compact;
  final ValueChanged<bool> onSolo;

  @override
  Widget build(BuildContext context) {
    return PanelCard(
      padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 18, vertical: compact ? 8 : 12),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Image.asset('assets/icons/icon.png', width: compact ? 44 : 72, height: compact ? 44 : 72),
          ),
          SizedBox(width: compact ? 10 : 16),
          Expanded(
            // Scales the wordmark down rather than ellipsizing it.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                'ليفت فور جلطة',
                maxLines: 1,
                softWrap: false,
                style: Theme.of(context).textTheme.displayLarge?.copyWith(fontSize: compact ? 30 : 40),
              ),
            ),
          ),
          SizedBox(width: compact ? 6 : 12),
          _ModeToggle(solo: solo, compact: compact, onChanged: onSolo),
        ],
      ),
    );
  }
}

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.solo, required this.compact, required this.onChanged});

  final bool solo;
  final bool compact;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(compact ? 3 : 4),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.border, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Pill(label: 'فردي', selected: solo, compact: compact, onTap: () => onChanged(true)),
          _Pill(label: 'ثنائي', selected: !solo, compact: compact, onTap: () => onChanged(false)),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.selected, required this.compact, required this.onTap});

  final String label;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 22, vertical: compact ? 8 : 11),
        decoration: BoxDecoration(
          color: selected ? AppColors.yellow : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? AppColors.border : Colors.transparent, width: 2),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
            fontSize: compact ? 14 : 16,
            color: selected ? AppColors.ink : AppColors.mutedOnCard,
          ),
        ),
      ),
    );
  }
}

class _ModePicker extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: PanelCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('اختر النمط', style: Theme.of(context).textTheme.headlineMedium),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: AppColors.cream),
                  ),
                ],
              ),
              const Text(
                'المضيف بيحدد النمط، والباقي بينضم.',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 14, color: AppColors.mutedOnCard),
              ),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 2.25,
                children: [
                  for (final mode in GameMode.values)
                    _ModeCard(mode: mode, onTap: () => Navigator.pop(context, mode)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({required this.mode, required this.onTap});

  final GameMode mode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final image = switch (mode) {
      GameMode.story2 || GameMode.story4 => 'assets/ui/cover_story.png',
      GameMode.pvp2v2 => 'assets/ui/cover_2v2.png',
      GameMode.pvp1v1 => 'assets/ui/cover_1v1.png',
    };
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(image, fit: BoxFit.cover),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xE6061E26)],
                  stops: [.3, 1],
                ),
              ),
            ),
            PositionedDirectional(
              start: 12,
              end: 12,
              bottom: 8,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    mode.label,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                      color: AppColors.cream,
                    ),
                  ),
                  Text(
                    mode.subtitle,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                      color: AppColors.creamAlt,
                    ),
                  ),
                ],
              ),
            ),
            PositionedDirectional(
              top: 8,
              end: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.yellow,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.border, width: 1.5),
                ),
                child: Text(
                  '${mode.requiredPlayers} لاعبين',
                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 11, color: AppColors.ink),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

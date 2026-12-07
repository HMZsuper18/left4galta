import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/game_mode.dart';
import '../../models/story_level.dart';
import '../../services/progress_store.dart';
import '../../services/room_controller.dart';
import '../../services/story_levels.dart';
import '../../theme/app_background.dart';
import '../../theme/app_colors.dart';
import '../widgets/chip_badge.dart';
import '../widgets/game_button.dart';
import '../widgets/panel_card.dart';
import 'lobby_screen.dart';

class LevelSelectScreen extends StatefulWidget {
  const LevelSelectScreen({super.key, required this.mode});

  final GameMode mode;

  @override
  State<LevelSelectScreen> createState() => _LevelSelectScreenState();
}

class _LevelSelectScreenState extends State<LevelSelectScreen> {
  bool _starting = false;

  @override
  Widget build(BuildContext context) {
    final progress = context.watch<ProgressStore>();
    final completed = progress.completedCount(widget.mode);
    final unlocked = progress.unlocked(widget.mode);
    final levels = StoryLevels.forMode(widget.mode);
    final size = MediaQuery.sizeOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    // Tight phones and large fonts drop the secondary header furniture so the
    // title never gets squeezed to zero width.
    final compact = size.width < 760 || textScale > 1.25;
    // Fewer, bigger tiles when the text needs room; the grid stays scrollable.
    var columns = size.width >= 620 ? 5 : (size.width >= 500 ? 4 : 3);
    if (textScale > 1.2 && columns > 4) columns = 4;
    if (textScale >= 1.6) columns = 3;

    return Scaffold(
      body: Stack(
        children: [
          AppBackground(
            child: SafeArea(
              minimum: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _Header(
                    mode: widget.mode,
                    completed: completed,
                    unlocked: unlocked,
                    compact: compact,
                    onIntro: () => _showIntro(context, replay: true),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: GridView.builder(
                      padding: const EdgeInsets.only(bottom: 12),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 1.55,
                      ),
                      itemCount: levels.length,
                      itemBuilder: (context, index) {
                        final level = levels[index];
                        return _LevelTile(
                          level: level,
                          locked: !progress.isUnlocked(widget.mode, level.index),
                          completed: progress.isCompleted(widget.mode, level.index),
                          current: level.index == unlocked,
                          onTap: () => _start(level, progress),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_starting)
            const Positioned.fill(
              child: ColoredBox(
                color: Color(0x66000000),
                child: Center(
                  child: SizedBox(width: 54, height: 54, child: CircularProgressIndicator(strokeWidth: 4)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _start(StoryLevel level, ProgressStore progress) async {
    if (_starting) return;
    if (!progress.isUnlocked(widget.mode, level.index)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اخلص المرحلة اللي قبلها الأول')));
      return;
    }
    if (level.index == 1 && !progress.isCompleted(widget.mode, 1)) {
      await _showIntro(context);
      if (!mounted) return;
    }
    setState(() => _starting = true);
    final controller = context.read<RoomController>();
    try {
      await controller
          .hostRoom(mode: widget.mode, solo: true, level: level.index)
          .timeout(const Duration(seconds: 25));
    } catch (_) {}
    if (!mounted) return;
    setState(() => _starting = false);
    if (controller.room != null) {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LobbyScreen()));
      if (mounted) setState(() {});
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(controller.error ?? 'تعذر فتح الغرفة')),
      );
    }
  }

  Future<void> _showIntro(BuildContext context, {bool replay = false}) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 80, vertical: 40),
        child: PanelCard(
          padding: const EdgeInsets.fromLTRB(26, 20, 26, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.menu_book_rounded, color: AppColors.yellow, size: 30),
                  const SizedBox(width: 10),
                  Text('الموسم الأول', style: Theme.of(context).textTheme.displayMedium?.copyWith(fontSize: 28)),
                  const Spacer(),
                  if (replay)
                    IconButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      icon: const Icon(Icons.close_rounded),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              const Flexible(
                child: SingleChildScrollView(
                  child: Text(
                    'في يوم من الأيام، كان اتنين ماشيين وسط الغابة. فجأة نزلت عليهم طائرة درون وخطفتهم.\n\n'
                    'الدرون كانت ملك واحد غني اسمه بوستر امبوستر. هو وأصحابه الأغنياء بيخطفوا ناس ويتسلوا وهم بيتفرجوا عليهم وهم بيعدوا مراحل مليانة زومبي.\n\n'
                    'بس الاتنين دول مش من النوع اللي يستسلم بسهولة. لازم يعدوا ٥٠ مرحلة، وبعدها يهربوا من الأغنياء الأشرار.',
                    textDirection: TextDirection.rtl,
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 16, height: 1.7, color: AppColors.cream),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: GameButton(
                      label: 'يلا نبدأ',
                      icon: Icons.play_arrow_rounded,
                      onPressed: () => Navigator.pop(dialogContext),
                    ),
                  ),
                  if (replay) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: GameButton(
                        label: 'قفل',
                        icon: Icons.close_rounded,
                        style: GameButtonStyle.ghost,
                        onPressed: () => Navigator.pop(dialogContext),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.mode,
    required this.completed,
    required this.unlocked,
    required this.compact,
    required this.onIntro,
  });

  final GameMode mode;
  final int completed;
  final int unlocked;
  final bool compact;
  final VoidCallback onIntro;

  @override
  Widget build(BuildContext context) {
    return PanelCard(
      padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 16, vertical: 8),
      child: Row(
        children: [
          IconButton.filledTonal(
            tooltip: 'رجوع',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back_rounded),
            style: IconButton.styleFrom(
              backgroundColor: AppColors.teal,
              foregroundColor: AppColors.cream,
              minimumSize: const Size(48, 48),
              side: const BorderSide(color: AppColors.border, width: 2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  mode == GameMode.story4 ? 'قصة تعاونية ٤' : 'قصة تعاونية',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.displayMedium?.copyWith(fontSize: compact ? 20 : 30),
                ),
                if (!compact)
                  Text(
                    'الموسم الأول • ${StoryLevels.maxLevel} مرحلة',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, color: AppColors.mutedOnCard),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ChipBadge(
            label: '\u2066$completed / ${StoryLevels.maxLevel}\u2069',
            color: AppColors.mint,
            icon: Icons.check_circle_rounded,
          ),
          if (!compact) ...[
            const SizedBox(width: 8),
            ChipBadge(label: 'المرحلة $unlocked', color: AppColors.yellow, icon: Icons.flag_rounded),
            const SizedBox(width: 10),
            SizedBox(
              width: 128,
              child: GameButton(
                label: 'القصة',
                icon: Icons.menu_book_rounded,
                style: GameButtonStyle.ghost,
                onPressed: onIntro,
              ),
            ),
          ] else ...[
            const SizedBox(width: 6),
            IconButton.filledTonal(
              tooltip: 'القصة',
              onPressed: onIntro,
              icon: const Icon(Icons.menu_book_rounded),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.tealDeep,
                foregroundColor: AppColors.cream,
                minimumSize: const Size(48, 48),
                side: const BorderSide(color: AppColors.border, width: 2),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LevelTile extends StatelessWidget {
  const _LevelTile({
    required this.level,
    required this.locked,
    required this.completed,
    required this.current,
    required this.onTap,
  });

  final StoryLevel level;
  final bool locked;
  final bool completed;
  final bool current;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final border = completed
        ? AppColors.mint
        : current
            ? AppColors.yellow
            : locked
                ? AppColors.muted.withValues(alpha: .28)
                : AppColors.border.withValues(alpha: .55);
    final color = locked ? AppColors.tealDeep : completed ? AppColors.surfaceAlt : AppColors.surface;
    final numberColor = locked
        ? AppColors.muted.withValues(alpha: .6)
        : completed
            ? AppColors.mint
            : current
                ? AppColors.yellow
                : AppColors.cream;
    // Grid text honours large fonts up to a point, then the tile itself scales
    // down, so a 70 dp tile never clips instead of overflowing.
    final scaler = MediaQuery.textScalerOf(context);
    final capped = TextScaler.linear(scaler.scale(10) / 10 > 1.4 ? 1.4 : (scaler.scale(10) / 10 < 1 ? 1 : scaler.scale(10) / 10));
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: locked ? null : onTap,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final pad = constraints.maxWidth < 120 ? 8.0 : 12.0;
            return Container(
              padding: EdgeInsets.symmetric(horizontal: pad, vertical: 6),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: border, width: 2),
              ),
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: capped),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.topStart,
                  child: SizedBox(
                    width: constraints.maxWidth - pad * 2 - 4,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              '${level.index}',
                              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 26, color: numberColor),
                            ),
                            const Spacer(),
                            if (locked)
                              const Icon(Icons.lock_rounded, size: 18, color: AppColors.muted)
                            else if (completed)
                              const Icon(Icons.check_circle_rounded, size: 20, color: AppColors.mint)
                            else if (level.isFinale)
                              const Icon(Icons.local_fire_department_rounded, size: 20, color: AppColors.orange),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          level.isFinale ? 'النهاية' : level.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            color: locked ? AppColors.muted : AppColors.creamAlt,
                          ),
                        ),
                        Text(
                          level.objectiveShort,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 10,
                            color: locked ? AppColors.muted.withValues(alpha: .6) : AppColors.mutedOnCard,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

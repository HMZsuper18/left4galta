import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/audio_service.dart';
import '../../services/settings_store.dart';
import '../../theme/app_background.dart';
import '../../theme/app_colors.dart';
import '../widgets/game_button.dart';
import '../widgets/panel_card.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsStore>();
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          minimum: const EdgeInsets.all(14),
          child: Column(
            children: [
              _TopBar(title: 'الإعدادات', onBack: () => Navigator.pop(context)),
              const SizedBox(height: 8),
              Expanded(
                child: SingleChildScrollView(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final audio = _AudioPanel(settings: settings);
                      final controls = _ControlsPanel(settings: settings);
                      // Two columns on a landscape phone keep every slider
                      // above the fold; one column on a narrow screen.
                      if (constraints.maxWidth >= 560) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: audio),
                            const SizedBox(width: 10),
                            Expanded(child: controls),
                          ],
                        );
                      }
                      return Column(children: [audio, const SizedBox(height: 10), controls]);
                    },
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // Every change is saved as it moves, so there is no "save" button
              // to press; only the reset is a real action.
              GameButton(
                label: 'استعادة الافتراضي',
                style: GameButtonStyle.ghost,
                icon: Icons.restart_alt_rounded,
                onPressed: settings.reset,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AudioPanel extends StatelessWidget {
  const _AudioPanel({required this.settings});

  final SettingsStore settings;

  @override
  Widget build(BuildContext context) {
    final ready = AudioService.instance.available;
    return PanelCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('الصوت', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 18, color: AppColors.cream)),
          const SizedBox(height: 2),
          if (!ready)
            Row(
              children: const [
                Icon(Icons.volume_off_rounded, color: AppColors.muted, size: 16),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'مفيش مخرج صوت على الجهاز ده',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: AppColors.mutedOnCard),
                  ),
                ),
              ],
            )
          else ...[
            Row(
              children: [
                const Text('كتم الصوت', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.cream)),
                const Spacer(),
                Switch(
                  value: settings.muted,
                  activeThumbColor: AppColors.orange,
                  onChanged: (value) => settings.update(muted: value),
                ),
              ],
            ),
            _SliderRow(
              label: 'الصوت العام',
              value: settings.masterVolume,
              enabled: !settings.muted,
              onChanged: (v) => settings.update(master: v),
            ),
            _SliderRow(
              label: 'المؤثرات',
              value: settings.sfxVolume,
              enabled: !settings.muted,
              onChanged: (v) => settings.update(sfx: v),
            ),
          ],
        ],
      ),
    );
  }
}

class _ControlsPanel extends StatelessWidget {
  const _ControlsPanel({required this.settings});

  final SettingsStore settings;

  @override
  Widget build(BuildContext context) {
    return PanelCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('التحكم', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 18, color: AppColors.cream)),
          const SizedBox(height: 2),
          Row(
            children: [
              const Expanded(
                child: Text('إطلاق تلقائي أثناء التصويب',
                    style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.cream)),
              ),
              Switch(
                value: settings.autoFire,
                activeThumbColor: AppColors.orange,
                onChanged: (value) => settings.update(autoFire: value),
              ),
            ],
          ),
          _SliderRow(
            label: 'حساسية التصويب',
            value: settings.aimSensitivity,
            min: .4,
            max: 2,
            onChanged: (v) => settings.update(aim: v),
          ),
          _SliderRow(
            label: 'حجم العصا',
            value: settings.joystickScale,
            min: .7,
            max: 1.5,
            onChanged: (v) => settings.update(joystickScale: v),
          ),
          _SliderRow(
            label: 'شفافية العصا',
            value: settings.joystickOpacity,
            min: .2,
            max: 1,
            onChanged: (v) => settings.update(joystickOpacity: v),
          ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton.filledTonal(
          onPressed: onBack,
          icon: const Icon(Icons.arrow_back_rounded),
          style: IconButton.styleFrom(
            backgroundColor: AppColors.tealDeep,
            foregroundColor: AppColors.cream,
            minimumSize: const Size(44, 44),
            side: const BorderSide(color: AppColors.border, width: 2),
          ),
        ),
        const SizedBox(width: 10),
        Text(title, style: Theme.of(context).textTheme.headlineLarge),
      ],
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.enabled = true,
  });

  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final double min;
  final double max;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.zero,
      child: Row(
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: enabled ? AppColors.cream : AppColors.muted,
              ),
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 5,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: SizedBox(
                height: 26,
                child: Slider(
                  value: value.clamp(min, max),
                  min: min,
                  max: max,
                  activeColor: enabled ? AppColors.orange : AppColors.surfaceHigh,
                  inactiveColor: AppColors.surfaceHigh,
                  onChanged: enabled ? onChanged : null,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Container(
            width: 44,
            padding: const EdgeInsets.symmetric(vertical: 3),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: enabled ? AppColors.yellow : AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: AppColors.border, width: 2),
            ),
            child: Text(
              value.toStringAsFixed(2),
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w900,
                fontSize: 11,
                color: enabled ? AppColors.ink : AppColors.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

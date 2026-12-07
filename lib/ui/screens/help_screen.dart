import 'package:flutter/material.dart';

import '../../theme/app_background.dart';
import '../../theme/app_colors.dart';
import '../widgets/game_button.dart';
import '../widgets/panel_card.dart';

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // On a 640x360 phone all three steps and the pinned button must fit.
    final compact = MediaQuery.sizeOf(context).height < 430;
    const steps = [
      (Icons.add_rounded, '١ — أنشئ غرفة', 'اختر النمط وافتح الغرفة من جهازك.'),
      (Icons.qr_code_2_rounded, '٢ — شارك الكود', 'اللاعب التاني يكتب الكود أو يمسح QR.'),
      (Icons.center_focus_strong_rounded, '٣ — العبوا سوا', 'فردي: تحكم كامل. ثنائي: جهاز يحرّك وجهاز يصوّب.'),
    ];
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
                  Text('كيف تلعب؟', style: Theme.of(context).textTheme.headlineLarge),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final step in steps) ...[
                        PanelCard(
                          padding: compact
                              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
                              : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          child: Row(
                            children: [
                              Container(
                                width: compact ? 40 : 54,
                                height: compact ? 40 : 54,
                                decoration: BoxDecoration(
                                  color: AppColors.orange,
                                  borderRadius: BorderRadius.circular(compact ? 12 : 16),
                                ),
                                child: Icon(step.$1, color: AppColors.ink, size: compact ? 24 : 30),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(step.$2, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: compact ? 15 : null)),
                                    const SizedBox(height: 2),
                                    Text(
                                      step.$3,
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: compact ? 12 : 14,
                                        color: AppColors.mutedOnCard,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: compact ? 6 : 10),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // Pinned so the way out is always on screen on a 640x360 phone;
              // the steps scroll above it.
              GameButton(
                label: 'فهمت',
                icon: Icons.check_rounded,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

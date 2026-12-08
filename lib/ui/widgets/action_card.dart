import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import 'game_glyph.dart';
import 'panel_card.dart';

class ActionCard extends StatelessWidget {
  const ActionCard({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.glyph,
    required this.onTap,
    this.accent = AppColors.orange,
    this.height = 92,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final GameGlyphType? glyph;
  final VoidCallback onTap;
  final Color accent;
  final double height;

  @override
  Widget build(BuildContext context) {
    final compact = height < 80;
    final iconBox = compact ? 38.0 : 52.0;
    return SizedBox(
      height: height,
      child: PanelCard(
        padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 16, vertical: compact ? 5 : 12),
        color: AppColors.surface,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          child: Row(
            children: [
              Container(
                width: iconBox,
                height: iconBox,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(compact ? 12 : 16),
                  border: Border.all(color: AppColors.border, width: 2),
                ),
                child: Center(
                  child: glyph != null
                      ? GameGlyph(
                          glyph!,
                          color: accent == AppColors.orange || accent == AppColors.yellow ? AppColors.ink : AppColors.cream,
                          size: compact ? 22 : 27,
                          strokeWidth: 1.9,
                        )
                      : Icon(icon, color: accent == AppColors.orange || accent == AppColors.yellow ? AppColors.ink : AppColors.cream, size: compact ? 22 : 28),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w900,
                        fontSize: compact ? 16 : 19,
                        color: AppColors.cream,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w600,
                          fontSize: compact ? 11 : 12,
                          color: AppColors.mutedOnCard,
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

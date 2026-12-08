import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';
import '../../services/audio_service.dart';
import '../../theme/app_theme.dart';
import 'game_glyph.dart';

enum GameButtonStyle { primary, secondary, ghost, danger, yellow }

class GameButton extends StatelessWidget {
  const GameButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.glyph,
    this.style = GameButtonStyle.primary,
    this.height = 58,
    this.expand = true,
    this.fontSize = 18,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final GameGlyphType? glyph;
  final GameButtonStyle style;
  final double height;
  final bool expand;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final (bg, fg, border) = switch (style) {
      // Ink on orange is 6.13:1; cream on orange was 2.35:1.
      GameButtonStyle.primary => (AppColors.orange, AppColors.ink, AppColors.border),
      GameButtonStyle.secondary => (AppColors.blue, AppColors.cream, AppColors.border),
      GameButtonStyle.ghost => (AppColors.tealDeep, AppColors.cream, AppColors.border),
      GameButtonStyle.danger => (AppColors.dangerFill, AppColors.cream, AppColors.border),
      GameButtonStyle.yellow => (AppColors.yellow, AppColors.ink, AppColors.border),
    };
    return SizedBox(
      height: height,
      width: expand ? double.infinity : null,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          boxShadow: enabled
              ? const [BoxShadow(color: AppColors.shadow, offset: Offset(0, 5), blurRadius: 10)]
              : null,
        ),
        child: Material(
          color: enabled ? bg : AppColors.disabledFill,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            side: BorderSide(
              color: enabled ? border : AppColors.borderSoft,
              width: AppTheme.borderWidth,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed == null
                ? null
                : () {
                    AudioService.instance.play(Sfx.uiClick, gain: .5);
                    onPressed!();
                  },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (glyph != null) ...[
                    GameGlyph(
                      glyph!,
                      color: enabled ? fg : AppColors.disabledText,
                      size: fontSize + 8,
                      strokeWidth: 1.9,
                    ),
                    const SizedBox(width: 10),
                  ] else if (icon != null) ...[
                    Icon(icon, color: enabled ? fg : AppColors.disabledText, size: fontSize + 8),
                    const SizedBox(width: 10),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w800,
                        fontSize: fontSize,
                        color: enabled ? fg : AppColors.disabledText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

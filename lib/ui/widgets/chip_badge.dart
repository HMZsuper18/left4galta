import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';

class ChipBadge extends StatelessWidget {
  const ChipBadge({
    super.key,
    required this.label,
    this.color = AppColors.mutedOnCard,
    this.fill = const Color(0x22235A64),
    this.icon,
  });

  final String label;
  final Color color;
  final Color fill;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: .65), width: 1.4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w700,
              fontSize: 12,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

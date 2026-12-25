import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/theme/app_colors.dart';

/// The bar marked this as prepared.
class ReadyChip extends StatelessWidget {
  const ReadyChip({super.key, this.label = 'Listo'});

  final String label;

  @override
  Widget build(BuildContext context) => _Chip(
        icon: LucideIcons.check,
        label: label,
        color: AppColors.secondaryDark,
        background: AppColors.statusGreen.withValues(alpha: 0.16),
      );
}

/// The bar ran out of this product.
class OutChip extends StatelessWidget {
  const OutChip({super.key});

  @override
  Widget build(BuildContext context) => _Chip(
        icon: LucideIcons.x,
        label: 'Se acabó',
        color: AppColors.statusRed,
        background: AppColors.statusRed.withValues(alpha: 0.14),
      );
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.icon,
    required this.label,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(6)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 2),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 10.5,
                height: 1.1,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
          ],
        ),
      );
}

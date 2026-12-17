import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../theme/app_colors.dart';

/// Chip redondo de la PWA (`px-3 py-1.5 rounded-full border text-[12px] font-bold`).
///
/// - [selected]: fondo primario 16 % y borde primario.
/// - [outlineOnly]: sin relleno (los chips de acción "+ Nueva").
/// - [onDelete]: muestra una "x" roja que borra el chip.
class PwaPill extends StatelessWidget {
  const PwaPill({
    super.key,
    required this.label,
    this.selected = false,
    this.icon,
    this.outlineOnly = false,
    this.onTap,
    this.onDelete,
  });

  final String label;
  final bool selected;
  final IconData? icon;
  final bool outlineOnly;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final Color background;
    if (selected) {
      background = AppColors.primary.withValues(alpha: 0.16);
    } else if (outlineOnly) {
      background = Colors.transparent;
    } else {
      background = dark ? AppColors.darkCard : AppColors.lightCard;
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? AppColors.primary : scheme.outline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: scheme.onSurface),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
            ),
            if (onDelete != null) ...[
              const SizedBox(width: 4),
              InkWell(
                onTap: onDelete,
                borderRadius: BorderRadius.circular(999),
                child: const Icon(LucideIcons.x, size: 13, color: AppColors.statusRed),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

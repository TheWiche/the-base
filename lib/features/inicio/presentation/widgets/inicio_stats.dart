import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_text_styles.dart';

class InicioStatsRow extends StatelessWidget {
  const InicioStatsRow({
    super.key,
    required this.openTables,
    required this.radarCount,
    required this.balance,
    required this.isDark,
  });

  final int openTables;
  final int radarCount;
  final int balance;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: InicioStatCard(
            icon: LucideIcons.utensilsCrossed,
            label: 'Mesas',
            value: '$openTables',
            accent: AppColors.primary,
            isDark: isDark,
            onTap: () => context.go('/tables'),
          ),
        ),
        const SizedBox(width: AppDimensions.space10),
        Expanded(
          child: InicioStatCard(
            icon: LucideIcons.clipboardList,
            label: 'Pedidos',
            value: '$radarCount',
            accent: radarCount > 0 ? AppColors.statusOrange : AppColors.statusGreen,
            isDark: isDark,
            onTap: () => context.go('/radar'),
          ),
        ),
        const SizedBox(width: AppDimensions.space10),
        Expanded(
          child: InicioStatCard(
            icon: LucideIcons.wallet,
            label: 'Saldo',
            value: balance == 0 ? '--' : balance.toCop,
            accent: balance >= 0 ? AppColors.statusGreen : AppColors.statusRed,
            isDark: isDark,
            onTap: () => context.go('/'),
          ),
        ),
      ],
    );
  }
}

class InicioStatCard extends StatelessWidget {
  const InicioStatCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
    required this.isDark,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color accent;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.space10,
            vertical: AppDimensions.space12,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            border: Border.all(
              color: Theme.of(context).colorScheme.outline,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: accent, size: 20),
              const SizedBox(height: AppDimensions.space6),
              Text(
                value,
                style: AppTextStyles.labelMedium.copyWith(
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: AppTextStyles.labelSmall.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Acciones Ergonómicas (Thumb Zone) ──────────────────────────────────────────

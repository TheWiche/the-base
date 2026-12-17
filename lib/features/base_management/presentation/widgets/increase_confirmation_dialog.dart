import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/constants/app_strings.dart';
import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_text_styles.dart';

class WalletIncreaseConfirmationDialog extends StatelessWidget {
  const WalletIncreaseConfirmationDialog({
    super.key,
    required this.amount,
    required this.onConfirm,
    required this.onCancel,
  });

  final int amount;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final time =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    return AlertDialog(
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimensions.cardBorderRadius),
        side: BorderSide(color: Theme.of(context).colorScheme.outline),
      ),
      icon: const Icon(
        LucideIcons.trendingUp,
        color: AppColors.primary,
        size: AppDimensions.iconXl,
      ),
      title: Text(
        '¿Confirmar Incremento?',
        style: AppTextStyles.headlineSmall.copyWith(color: Theme.of(context).colorScheme.onSurface),
        textAlign: TextAlign.center,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Se agregarán ${amount.toCop} a tu base.\nEsta acción quedará registrada con la hora exacta.',
            style: AppTextStyles.bodyMedium
                .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppDimensions.space16),
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppDimensions.space12, vertical: AppDimensions.space10),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(LucideIcons.clock, color: AppColors.primary, size: 16),
                const SizedBox(width: 8),
                Text(
                  time,
                  style: AppTextStyles.mono.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.space20),
          SizedBox(
            height: AppDimensions.buttonHeightMd,
            child: FilledButton(
              onPressed: () {
                HapticFeedback.mediumImpact();
                onConfirm();
              },
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                ),
              ),
              child: Text(
                AppStrings.actionConfirm,
                style: AppTextStyles.labelLarge.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppDimensions.space4),
          TextButton(
            onPressed: onCancel,
            child: Text(
              AppStrings.actionCancel,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
      actions: const [],
    );
  }
}

// ── Decrease Base Bottom Sheet ─────────────────────────────────────────────────

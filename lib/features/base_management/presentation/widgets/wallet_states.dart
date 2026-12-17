import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/constants/app_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_text_styles.dart';
import 'incremento_button.dart';

class WalletLoadingBody extends StatelessWidget {
  const WalletLoadingBody({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: CircularProgressIndicator(color: AppColors.brand),
    );
  }
}

// ── Error state ────────────────────────────────────────────────────────────────

class WalletErrorBody extends StatelessWidget {
  const WalletErrorBody({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.pagePaddingH),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.circleAlert, color: AppColors.statusRed, size: 64),
            const SizedBox(height: AppDimensions.space16),
            Text(AppStrings.errorGeneric,
                style: AppTextStyles.headlineSmall, textAlign: TextAlign.center),
            const SizedBox(height: AppDimensions.space8),
            Text(message, style: AppTextStyles.bodySmall, textAlign: TextAlign.center),
            const SizedBox(height: AppDimensions.space24),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(LucideIcons.refreshCw),
              label: const Text(AppStrings.actionRetry),
            ),
          ],
        ),
      ),
    );
  }
}

// ── No-shift state ─────────────────────────────────────────────────────────────

class WalletNoShiftBody extends StatelessWidget {
  const WalletNoShiftBody({
    super.key,
    required this.isLoading,
    required this.baseAmount,
    required this.onIniciarTurno,
  });

  final bool isLoading;
  final int baseAmount;
  final VoidCallback onIniciarTurno;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          children: [
            // Acceso a Configuración sin necesidad de turno activo.
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                tooltip: 'Configuración',
                onPressed: () => context.push('/settings'),
                icon: const Icon(LucideIcons.settings, size: 21),
                color: scheme.onSurface,
              ),
            ),
            const Spacer(),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 112,
                    height: 112,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      LucideIcons.wallet,
                      color: AppColors.primary,
                      size: 58,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Sin turno activo',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      height: 1.33,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Inicia tu turno para activar la billetera y comenzar a tomar pedidos.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 15,
                      height: 1.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
            IniciarTurnoButton(
              isLoading: isLoading,
              amount: baseAmount,
              onPressed: onIniciarTurno,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Active dashboard ───────────────────────────────────────────────────────────

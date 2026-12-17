import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

class IncrementoButton extends StatelessWidget {
  const IncrementoButton({
    super.key,
    required this.onPressed,
    required this.amount,
    this.isLoading = false,
    this.isEnabled = true,
  });

  final VoidCallback onPressed;
  final int amount;
  final bool isLoading;
  final bool isEnabled;

  /// "SUBIR BASE (+$ 100.000)", igual al botón de la PWA (54px, radio 14).
  @override
  Widget build(BuildContext context) {
    final canTap = isEnabled && !isLoading;
    return Opacity(
      opacity: canTap ? 1.0 : 0.4,
      child: Material(
        color: AppColors.primary,
        elevation: 1,
        shadowColor: Colors.black.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: canTap
              ? () {
                  HapticFeedback.mediumImpact();
                  onPressed();
                }
              : null,
          child: SizedBox(
            width: double.infinity,
            height: 54,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(LucideIcons.trendingUp, size: 20, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  'SUBIR BASE (+${amount.toCop})',
                  style: const TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Variant used for the "Iniciar Turno" first-launch action (same look as the PWA).
class IniciarTurnoButton extends StatelessWidget {
  const IniciarTurnoButton({
    super.key,
    required this.onPressed,
    required this.amount,
    this.isLoading = false,
  });

  final VoidCallback onPressed;
  final int amount;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: isLoading ? 0.5 : 1,
      child: Material(
        color: AppColors.primary,
        elevation: 3,
        shadowColor: Colors.black.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: isLoading
              ? null
              : () {
                  HapticFeedback.heavyImpact();
                  onPressed();
                },
          child: SizedBox(
            width: double.infinity,
            height: 54,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(LucideIcons.play, size: 18, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  isLoading ? 'Iniciando turno...' : 'Iniciar Turno (${amount.toCop})',
                  style: const TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

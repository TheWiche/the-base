import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Fila de botones de los diálogos de la PWA: "Cancelar" con borde y la acción
/// principal rellena, ambos de 44 px de alto y radio 12.
class PwaDialogActions extends StatelessWidget {
  const PwaDialogActions({
    super.key,
    required this.confirmLabel,
    required this.onConfirm,
    this.onCancel,
    this.confirmColor = AppColors.primary,
    this.busy = false,
  });

  final String confirmLabel;
  final VoidCallback onConfirm;
  final VoidCallback? onCancel;
  final Color confirmColor;

  /// Con `true` el botón principal queda inactivo (la acción está en curso).
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 44,
            child: OutlinedButton(
              onPressed: onCancel ?? () => Navigator.of(context).pop(),
              style: OutlinedButton.styleFrom(
                foregroundColor: scheme.onSurface,
                side: BorderSide(color: scheme.outline),
                shape: shape,
              ),
              child: const Text(
                'Cancelar',
                style: TextStyle(fontFamily: 'Nunito', fontSize: 14, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SizedBox(
            height: 44,
            child: Opacity(
              opacity: busy ? 0.5 : 1,
              child: FilledButton(
                onPressed: busy ? null : onConfirm,
                style: FilledButton.styleFrom(
                  backgroundColor: confirmColor,
                  disabledBackgroundColor: confirmColor,
                  foregroundColor: Colors.white,
                  disabledForegroundColor: Colors.white,
                  elevation: 0,
                  shape: shape,
                ),
                child: Text(
                  confirmLabel,
                  style: const TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/theme/app_colors.dart';

/// Contenido del diálogo "Nueva Mesa" (igual al `NewTableDialog` de la PWA).
/// Se muestra dentro de `showPwaDialog`.
class NewTableDialog extends StatefulWidget {
  const NewTableDialog({
    super.key,
    required this.tableNumber,
    required this.onOpen,
  });

  /// Número asignado automáticamente para la mesa.
  final int tableNumber;

  /// Callback al confirmar con el apodo opcional.
  final Future<void> Function(String? apodo) onOpen;

  @override
  State<NewTableDialog> createState() => _NewTableDialogState();
}

class _NewTableDialogState extends State<NewTableDialog> {
  final _apodoController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _apodoController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    final apodo = _apodoController.text.trim();
    await widget.onOpen(apodo.isEmpty ? null : apodo);
    if (mounted) Navigator.of(context).pop();
  }

  TextStyle _style(double size, FontWeight w, Color? color) => TextStyle(
        fontFamily: 'Nunito',
        fontSize: size,
        fontWeight: w,
        color: color,
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(LucideIcons.utensilsCrossed,
                size: 28, color: AppColors.primary),
            const SizedBox(width: 12),
            Text('Nueva Mesa',
                style: _style(18, FontWeight.w700, scheme.onSurface)),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
          ),
          child: Column(
            children: [
              Text(
                '${widget.tableNumber}',
                style: _style(46, FontWeight.w800, AppColors.primary)
                    .copyWith(height: 1),
              ),
              const SizedBox(height: 4),
              Text(
                'Mesa asignada automáticamente',
                style: _style(12, FontWeight.w600,
                    AppColors.primary.withValues(alpha: 0.85)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text('Apodo (opcional)',
            style: _style(12, FontWeight.w700, scheme.onSurfaceVariant)),
        const SizedBox(height: 4),
        Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outline),
          ),
          child: Row(
            children: [
              Icon(LucideIcons.tag, size: 18, color: scheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _apodoController,
                  autofocus: true,
                  maxLength: 40,
                  textCapitalization: TextCapitalization.sentences,
                  style: _style(15, FontWeight.w600, scheme.onSurface),
                  cursorColor: AppColors.primary,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    counterText: '',
                    hintText: 'Ej: Los cumpleañeros',
                    hintStyle: _style(15, FontWeight.w600,
                        scheme.onSurfaceVariant.withValues(alpha: 0.6)),
                  ),
                  onSubmitted: (_) => _submit(),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                foregroundColor: scheme.onSurfaceVariant,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text('Cancelar', style: _style(14, FontWeight.w700, null)),
            ),
            FilledButton.icon(
              onPressed: _isSubmitting ? null : _submit,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(LucideIcons.check, size: 18),
              label: Text(
                _isSubmitting ? 'Abriendo...' : 'ABRIR MESA',
                style: _style(14, FontWeight.w800, Colors.white),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

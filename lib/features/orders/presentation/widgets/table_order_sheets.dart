import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/order_item_entity.dart';

class OrderItemActionSheet extends StatelessWidget {
  const OrderItemActionSheet({
    super.key,
    required this.item,
    required this.onRepeat,
    required this.onCancel,
    required this.onDelete,
  });

  final OrderItemEntity item;
  final VoidCallback onRepeat;
  final VoidCallback onCancel;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget action(IconData icon, String label, Color color, VoidCallback tap) {
      return InkWell(
        onTap: tap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 12),
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: color == AppColors.primary ? scheme.onSurface : color,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${item.quantity}× ${item.productName}',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      height: 1.5,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => Navigator.of(context).pop(),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(LucideIcons.x, size: 20, color: scheme.onSurface),
                  ),
                ),
              ],
            ),
          ),
          if (!item.isCancelled) action(LucideIcons.repeat, 'Repetir', AppColors.primary, onRepeat),
          if (!item.isCancelled && !item.isPaid) ...[
            const SizedBox(height: 8),
            action(LucideIcons.circleX, 'Cancelar ítem', AppColors.statusRed, onCancel),
          ],
          if (item.isCancelled)
            action(LucideIcons.trash2, 'Eliminar', AppColors.statusRed, onDelete),
        ],
      ),
    );
  }
}

// ── Diálogos ─────────────────────────────────────────────────────────────────────

class OrderRepeatRoundContent extends StatelessWidget {
  const OrderRepeatRoundContent({
    super.key,
    required this.count,
    required this.onCancel,
    required this.onConfirm,
  });

  final int count;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(LucideIcons.repeat, size: 38, color: AppColors.primary),
        const SizedBox(height: 16),
        Text(
          '¿Repetir ronda?',
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Se repetirá la última ronda: $count '
          '${count == 1 ? 'ítem nuevo' : 'ítems nuevos'} (pendientes).',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 14,
            height: 1.5,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: onCancel,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  foregroundColor: scheme.onSurface,
                  side: BorderSide(color: scheme.outline),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Cancelar',
                    style:
                        TextStyle(fontFamily: 'Nunito', fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: onConfirm,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Repetir',
                    style:
                        TextStyle(fontFamily: 'Nunito', fontSize: 16, fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Devuelve null (cancelar), '' (quitar apodo) o el apodo nuevo.
class OrderRenameApodoContent extends StatefulWidget {
  const OrderRenameApodoContent({super.key, required this.initial, required this.hasApodo});

  final String initial;
  final bool hasApodo;

  @override
  State<OrderRenameApodoContent> createState() => OrderRenameApodoContentState();
}

class OrderRenameApodoContentState extends State<OrderRenameApodoContent> {
  late final TextEditingController _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    TextStyle style(double size, FontWeight w, Color? c) =>
        TextStyle(fontFamily: 'Nunito', fontSize: size, fontWeight: w, color: c);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Apodo de la mesa', style: style(18, FontWeight.w700, scheme.onSurface)),
        const SizedBox(height: 16),
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outline),
          ),
          child: TextField(
            controller: _controller,
            autofocus: true,
            maxLength: 40,
            textCapitalization: TextCapitalization.sentences,
            style: style(15, FontWeight.w600, scheme.onSurface),
            cursorColor: AppColors.primary,
            decoration: InputDecoration(
              isCollapsed: true,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              counterText: '',
              hintText: 'ej. Los cumpleañeros',
              hintStyle: style(15, FontWeight.w600, scheme.onSurfaceVariant.withValues(alpha: 0.6)),
            ),
            onSubmitted: (_) => Navigator.of(context).pop(_controller.text.trim()),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              style: TextButton.styleFrom(
                foregroundColor: scheme.onSurfaceVariant,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              child: Text('Cancelar', style: style(14, FontWeight.w700, null)),
            ),
            if (widget.hasApodo) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => Navigator.of(context).pop(''),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.statusRed,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                child: Text('Quitar', style: style(14, FontWeight.w700, null)),
              ),
            ],
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text('Guardar', style: style(14, FontWeight.w800, Colors.white)),
            ),
          ],
        ),
      ],
    );
  }
}

// ── Error state ──────────────────────────────────────────────────────────────────

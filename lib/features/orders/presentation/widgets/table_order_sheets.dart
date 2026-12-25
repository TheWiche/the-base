import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/theme/app_colors.dart';
import '../../../bar_link/presentation/widgets/bar_choice_buttons.dart';
import '../../../tables/domain/entities/table_session_entity.dart';
import '../../domain/entities/order_item_entity.dart';

enum _ItemView { menu, note, move }

/// Opciones de un ítem del tiquete: cambiar la cantidad, poner una nota,
/// repetirlo, pasarlo a otra mesa o cancelarlo (igual que ItemActionSheet de la PWA).
class OrderItemActionSheet extends StatefulWidget {
  const OrderItemActionSheet({
    super.key,
    required this.item,
    required this.otherTables,
    required this.onQuantity,
    required this.onNote,
    required this.onMove,
    required this.onRepeat,
    required this.onCancel,
    required this.onDelete,
    this.linkedToBar = false,
    this.onToBar,
  });

  final OrderItemEntity item;

  /// Otras mesas abiertas, como destinos de "Mover".
  final List<TableSessionEntity> otherTables;

  /// Con la barra conectada se elige qué se envía; si no, `toBar` llega null.
  final bool linkedToBar;
  final void Function(bool toBar)? onToBar;
  final void Function(int quantity, bool? toBar) onQuantity;
  final void Function(String note) onNote;
  final void Function(TableSessionEntity target) onMove;
  final void Function(bool? toBar) onRepeat;
  final VoidCallback onCancel;
  final VoidCallback onDelete;

  @override
  State<OrderItemActionSheet> createState() => OrderItemActionSheetState();
}

class OrderItemActionSheetState extends State<OrderItemActionSheet> {
  _ItemView _view = _ItemView.menu;
  late int _quantity = widget.item.quantity;
  late final TextEditingController _note = TextEditingController(text: widget.item.note ?? '');

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final item = widget.item;
    final editable = !item.isCancelled && !item.isPaid;
    final addsPending = item.status == OrderItemStatus.delivered && _quantity > item.quantity;

    Widget action(IconData icon, String label, Color color, VoidCallback? tap) {
      return Opacity(
        opacity: tap == null ? 0.4 : 1,
        child: InkWell(
          onTap: tap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: color == AppColors.primary ? scheme.onSurface : color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget stepper(IconData icon, String label, VoidCallback? tap) => Semantics(
          button: true,
          label: label,
          child: Opacity(
            opacity: tap == null ? 0.35 : 1,
            child: InkWell(
              onTap: tap,
              customBorder: const CircleBorder(),
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: scheme.outline),
                ),
                child: Icon(icon, size: 18, color: scheme.onSurface),
              ),
            ),
          ),
        );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                if (_view != _ItemView.menu)
                  InkWell(
                    onTap: () => setState(() => _view = _ItemView.menu),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(LucideIcons.chevronLeft, size: 20, color: scheme.onSurface),
                    ),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${item.quantity}× ${item.productName}',
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          height: 1.5,
                          color: scheme.onSurface,
                        ),
                      ),
                      if (_view == _ItemView.menu && (item.note ?? '').isNotEmpty)
                        Text(
                          item.note!,
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 12.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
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
          if (_view == _ItemView.menu) ...[
            if (editable)
              Container(
                padding: const EdgeInsets.all(14),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: scheme.outline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Cantidad',
                            style: TextStyle(
                              fontFamily: 'Nunito',
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                        stepper(
                          LucideIcons.minus,
                          'Quitar uno',
                          _quantity <= 1 ? null : () => setState(() => _quantity--),
                        ),
                        SizedBox(
                          width: 44,
                          child: Text(
                            '$_quantity',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'Nunito',
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                        stepper(LucideIcons.plus, 'Agregar uno', () => setState(() => _quantity++)),
                      ],
                    ),
                    if (addsPending)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'Las unidades nuevas quedan pendientes en Pedidos.',
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 12,
                            color: AppColors.statusOrange,
                          ),
                        ),
                      ),
                    if (widget.linkedToBar && _quantity > item.quantity) ...[
                      const SizedBox(height: 12),
                      BarChoiceButtons(
                        sendLabel: 'Enviar ${_quantity - item.quantity} más a la barra',
                        onChoose: (toBar) => widget.onQuantity(_quantity, toBar),
                      ),
                    ] else if (_quantity != item.quantity) ...[
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => widget.onQuantity(_quantity, null),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text(
                          'Guardar cantidad ($_quantity)',
                          style: const TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            if (widget.linkedToBar && editable && item.isActive)
              action(
                item.toBar ?? false ? LucideIcons.notebookPen : LucideIcons.send,
                item.toBar ?? false ? 'Quitar de la barra (solo anotar)' : 'Enviar a la barra',
                AppColors.primary,
                () => widget.onToBar?.call(!(item.toBar ?? false)),
              ),
            if (editable)
              action(
                LucideIcons.stickyNote,
                (item.note ?? '').isEmpty ? 'Agregar nota' : 'Editar nota',
                AppColors.primary,
                () => setState(() => _view = _ItemView.note),
              ),
            if (!item.isCancelled)
              action(
                LucideIcons.repeat,
                widget.linkedToBar ? 'Repetir y enviar a la barra' : 'Repetir',
                AppColors.primary,
                () => widget.onRepeat(widget.linkedToBar ? true : null),
              ),
            if (!item.isCancelled && widget.linkedToBar)
              action(
                LucideIcons.repeat,
                'Repetir, solo anotar',
                AppColors.primary,
                () => widget.onRepeat(false),
              ),
            if (editable)
              action(
                LucideIcons.arrowRightLeft,
                widget.otherTables.isEmpty ? 'No hay otra mesa abierta' : 'Mover a otra mesa',
                AppColors.primary,
                widget.otherTables.isEmpty ? null : () => setState(() => _view = _ItemView.move),
              ),
            if (editable)
              action(LucideIcons.circleX, 'Cancelar ítem', AppColors.statusRed, widget.onCancel),
            if (item.isCancelled)
              action(LucideIcons.trash2, 'Eliminar', AppColors.statusRed, widget.onDelete),
          ],
          if (_view == _ItemView.note) ...[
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
                controller: _note,
                autofocus: true,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
                cursorColor: AppColors.primary,
                decoration: InputDecoration(
                  isCollapsed: true,
                  contentPadding: EdgeInsets.zero,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  counterText: '',
                  hintText: 'Ej: sin hielo',
                  hintStyle: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
                  ),
                ),
                onSubmitted: (_) => widget.onNote(_note.text),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => widget.onNote(_note.text),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text(
                'Guardar nota',
                style: TextStyle(fontFamily: 'Nunito', fontSize: 14, fontWeight: FontWeight.w800),
              ),
            ),
          ],
          if (_view == _ItemView.move)
            for (final table in widget.otherTables)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: scheme.outline),
                  ),
                  child: action(
                    LucideIcons.arrowRightLeft,
                    table.inline,
                    AppColors.primary,
                    () => widget.onMove(table),
                  ),
                ),
              ),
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
    this.linkedToBar = false,
    this.soldOut = const [],
  });

  final int count;
  final bool linkedToBar;

  /// Productos de la ronda que la barra ya no tiene.
  final List<String> soldOut;
  final VoidCallback onCancel;
  final void Function(bool? toBar) onConfirm;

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
        if (linkedToBar) ...[
          BarChoiceButtons(
            sendLabel: 'Repetir y enviar a la barra',
            soldOut: soldOut,
            onChoose: onConfirm,
          ),
          const SizedBox(height: 12),
        ],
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
            if (!linkedToBar) ...[
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () => onConfirm(null),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('Repetir',
                      style: TextStyle(
                          fontFamily: 'Nunito', fontSize: 16, fontWeight: FontWeight.w800)),
                ),
              ),
            ],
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

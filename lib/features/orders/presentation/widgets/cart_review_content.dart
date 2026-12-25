import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/pwa_text_field.dart';
import '../../../bar_link/domain/sold_out.dart';
import '../../../bar_link/presentation/widgets/bar_choice_buttons.dart';
import 'add_item_sub_sheets.dart';
import 'sub_sheet_parts.dart';

class CartReviewContent extends StatelessWidget {
  const CartReviewContent({
    super.key,
    required this.cart,
    required this.count,
    required this.total,
    required this.submitting,
    required this.onChangeQty,
    required this.onEditNote,
    required this.onSubmit,
    this.linkedToBar = false,
    this.soldOut = const [],
  });

  final List<CartEntry> cart;
  final int count;
  final int total;
  final bool submitting;
  final void Function(CartEntry entry, int delta) onChangeQty;
  final void Function(CartEntry entry) onEditNote;

  /// Con la pantalla de la barra conectada se elige si el pedido se envía o solo se anota.
  final bool linkedToBar;

  /// Lo que la barra avisó que se acabó.
  final List<String> soldOut;

  /// `toBar` solo llega cuando el teléfono está conectado a la barra.
  final void Function(bool? toBar) onSubmit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget qtyButton(IconData icon, VoidCallback tap) => InkWell(
          onTap: tap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: scheme.outline),
            ),
            child: Icon(icon, size: 14, color: scheme.onSurface),
          ),
        );

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Tu pedido',
                    style: sheetT(18, FontWeight.w700, scheme.onSurface, height: 1.4)),
              ),
              const SheetCloseButton(padding: 4),
            ],
          ),
          const SizedBox(height: 12),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: cart.length,
              separatorBuilder: (_, __) => Divider(height: 1, thickness: 1, color: scheme.outline),
              itemBuilder: (_, i) {
                final e = cart[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: sheetT(14, FontWeight.w700, scheme.onSurface, height: 1.45)),
                            Text((e.price * e.quantity).toCop,
                                style: sheetT(12, FontWeight.w600, scheme.onSurfaceVariant,
                                    height: 1.33)),
                            if (e.note != null)
                              Text('↳ ${e.note}',
                                  style:
                                      sheetT(12, FontWeight.w400, AppColors.primary, height: 1.33)
                                          .copyWith(fontStyle: FontStyle.italic)),
                          ],
                        ),
                      ),
                      Tooltip(
                        message: 'Editar nota',
                        child: InkWell(
                          onTap: () => onEditNote(e),
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Icon(LucideIcons.penLine, size: 16, color: scheme.onSurface),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      qtyButton(LucideIcons.minus, () => onChangeQty(e, -1)),
                      SizedBox(
                        width: 24,
                        child: Text('${e.quantity}',
                            textAlign: TextAlign.center,
                            style: sheetT(14, FontWeight.w800, scheme.onSurface)),
                      ),
                      qtyButton(LucideIcons.plus, () => onChangeQty(e, 1)),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.only(top: 12),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: scheme.outline))),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Total', style: sheetT(15, FontWeight.w700, scheme.onSurface)),
                    Text(total.toCop, style: sheetT(18, FontWeight.w800, AppColors.secondaryDark)),
                  ],
                ),
                const SizedBox(height: 12),
                if (linkedToBar)
                  BarChoiceButtons(
                    sendLabel: 'Enviar a la barra ($count)',
                    enabled: cart.isNotEmpty && !submitting,
                    soldOut: {
                      for (final e in cart)
                        if (isSoldOut(e.name, soldOut)) e.name,
                    }.toList(),
                    onChoose: onSubmit,
                  )
                else
                  SheetPrimaryButton(
                    icon: LucideIcons.check,
                    label: 'Agregar a la mesa ($count)',
                    onTap: (cart.isEmpty || submitting) ? null : () => onSubmit(null),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Editar nota de una línea del pedido ───────────────────────────────────────

/// Devuelve el texto (puede ser vacío para quitar la nota) o null si se cancela.
class EditCartNoteContent extends StatefulWidget {
  const EditCartNoteContent({
    super.key,
    required this.name,
    required this.initial,
  });

  final String name;
  final String initial;

  @override
  State<EditCartNoteContent> createState() => _EditCartNoteContentState();
}

class _EditCartNoteContentState extends State<EditCartNoteContent> {
  late final TextEditingController _ctrl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.name, style: sheetT(15, FontWeight.w700, scheme.onSurface, height: 1.5)),
          const SizedBox(height: 12),
          PwaTextField(
            controller: _ctrl,
            hint: 'Ej: sin hielo, con limón...',
            autofocus: true,
            onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(
                  foregroundColor: scheme.onSurfaceVariant,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                ),
                child: Text('Cancelar', style: sheetT(14, FontWeight.w700, null)),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(_ctrl.text.trim()),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text('Guardar', style: sheetT(14, FontWeight.w800, Colors.white)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

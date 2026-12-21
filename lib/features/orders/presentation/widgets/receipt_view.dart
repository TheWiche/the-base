import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/constants/product_categories.dart';
import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/receipt_widgets.dart';
import '../../domain/entities/order_item_entity.dart';

// ── Helpers de agrupación ──────────────────────────────────────────────────────

/// Ítems consumidos (no cancelados), ordenados por hora ascendente.
List<OrderItemEntity> consumedItems(List<OrderItemEntity> items) {
  final list = items.where((i) => !i.isCancelled).toList()
    ..sort((a, b) => a.orderedAt.compareTo(b.orderedAt));
  return list;
}

int receiptTotal(List<OrderItemEntity> items) =>
    consumedItems(items).fold(0, (s, i) => s + i.lineTotal);

int receiptPaid(List<OrderItemEntity> items) =>
    consumedItems(items).where((i) => i.isPaid).fold(0, (s, i) => s + i.lineTotal);

// ── Encabezado del tiquete ─────────────────────────────────────────────────────

class ReceiptHeader extends StatelessWidget {
  const ReceiptHeader({
    super.key,
    required this.barName,
    required this.tableNumber,
    required this.openedAt,
    this.apodo,
  });

  final String barName;
  final int tableNumber;
  final DateTime openedAt;
  final String? apodo;

  @override
  Widget build(BuildContext context) {
    final opened = DateFormat('HH:mm', 'es_CO').format(openedAt);
    final sub = [
      'Mesa $tableNumber',
      if (apodo != null && apodo!.isNotEmpty) '"$apodo"',
      'abierta $opened',
    ].join('  ·  ');

    return Column(
      children: [
        Text(
          barName.toUpperCase(),
          style:
              AppTextStyles.receiptTitle.copyWith(color: Theme.of(context).colorScheme.onSurface),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),
        Text(
          sub,
          style: AppTextStyles.receiptSmall
              .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

// ── Línea de ítem ──────────────────────────────────────────────────────────────

class ReceiptItemLine extends StatelessWidget {
  const ReceiptItemLine({
    super.key,
    required this.quantity,
    required this.name,
    required this.total,
    this.note,
    this.statusColor,
    this.onLongPress,
    this.unitLabel,
    this.verticalPadding = 4,
  });

  final int quantity;
  final String name;
  final int total;
  final String? note;
  final Color? statusColor;
  final VoidCallback? onLongPress;

  /// Ej. "$8.000 c/u" para líneas agrupadas.
  final String? unitLabel;

  /// Aire sobre y bajo la línea (4 en la vista cronológica, 2 en la agrupada).
  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    final line = Padding(
      padding: EdgeInsets.symmetric(vertical: verticalPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (statusColor != null) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 7, right: 6),
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                  ),
                ),
              ],
              Expanded(
                child: Text(
                  '$quantity× $name',
                  style: AppTextStyles.receiptBody
                      .copyWith(color: Theme.of(context).colorScheme.onSurface),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                total.toCop,
                style: AppTextStyles.receiptBodyBold
                    .copyWith(color: Theme.of(context).colorScheme.onSurface),
              ),
            ],
          ),
          if (unitLabel != null)
            Padding(
              padding: const EdgeInsets.only(left: 0, top: 1),
              child: Text(
                unitLabel!,
                style: AppTextStyles.receiptSmall
                    .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          if (note != null && note!.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(left: statusColor != null ? 14 : 0),
              child: Text(
                '↳ $note',
                style: AppTextStyles.receiptSmall.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
        ],
      ),
    );

    if (onLongPress == null) return line;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onLongPress,
      onLongPress: onLongPress,
      child: line,
    );
  }
}

// ── Vista cronológica (bloques por hora) ───────────────────────────────────────

class ReceiptChronological extends StatelessWidget {
  const ReceiptChronological({
    super.key,
    required this.items,
    this.onLongPressItem,
  });

  final List<OrderItemEntity> items;
  final void Function(OrderItemEntity item)? onLongPressItem;

  @override
  Widget build(BuildContext context) {
    final consumed = consumedItems(items);
    if (consumed.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          'Mesa vacía — agrega el primer ítem.',
          style: AppTextStyles.receiptBody
              .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          textAlign: TextAlign.center,
        ),
      );
    }

    // Agrupar por bloque de hora (HH:mm), preservando el orden temporal.
    final blocks = <String, List<OrderItemEntity>>{};
    for (final it in consumed) {
      final key = DateFormat('HH:mm', 'es_CO').format(it.orderedAt);
      blocks.putIfAbsent(key, () => []).add(it);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in blocks.entries) ...[
          ReceiptTimeHeader(label: entry.key),
          for (final it in entry.value)
            ReceiptItemLine(
              quantity: it.quantity,
              name: it.productName,
              total: it.lineTotal,
              note: it.note,
              statusColor: _statusColor(context, it),
              onLongPress: onLongPressItem == null ? null : () => onLongPressItem!(it),
            ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class ReceiptTimeHeader extends StatelessWidget {
  const ReceiptTimeHeader({super.key, required this.label, this.top = 4});
  final String label;

  /// Aire sobre la hora (4 en el tiquete de mesa, 8 en Cobro).
  final double top;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: 2),
      child: Row(
        children: [
          Text(
            label,
            style: AppTextStyles.receiptSmall.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: DashedDivider(
              padding: EdgeInsets.zero,
              dashWidth: 4,
              dashGap: 4,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Vista agrupada (por categoría) ─────────────────────────────────────────────

class ReceiptGrouped extends StatelessWidget {
  const ReceiptGrouped({super.key, required this.items});

  final List<OrderItemEntity> items;

  @override
  Widget build(BuildContext context) {
    final consumed = consumedItems(items);
    if (consumed.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          'Mesa vacía.',
          style: AppTextStyles.receiptBody
              .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          textAlign: TextAlign.center,
        ),
      );
    }

    // categoría → (producto → [qty, total, unitPrice])
    final byCat = <String, List<OrderItemEntity>>{};
    for (final it in consumed) {
      byCat.putIfAbsent(it.menuCategoryOrOther, () => []).add(it);
    }
    final cats = byCat.keys.toList()
      ..sort((a, b) => categorySortIndex(a).compareTo(categorySortIndex(b)));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final cat in cats) ...[
          ReceiptCategoryHeader(
            label: cat,
            count: byCat[cat]!.fold(0, (s, i) => s + i.quantity),
            subtotal: byCat[cat]!.fold(0, (s, i) => s + i.lineTotal),
          ),
          ..._collapseByProduct(byCat[cat]!),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  List<Widget> _collapseByProduct(List<OrderItemEntity> catItems) {
    final map = <String, _CollapsedItem>{};
    for (final it in catItems) {
      final key = '${it.productName}|||${it.note ?? ''}';
      final existing = map[key];
      if (existing == null) {
        map[key] = _CollapsedItem(
          name: it.productName,
          note: it.note,
          quantity: it.quantity,
          total: it.lineTotal,
          unitPrice: it.price,
        );
      } else {
        existing.quantity += it.quantity;
        existing.total += it.lineTotal;
      }
    }
    return map.values.map((item) {
      return ReceiptItemLine(
        quantity: item.quantity,
        name: item.name,
        note: item.note,
        total: item.total,
        unitLabel: '${item.unitPrice.toCop} c/u',
        verticalPadding: 2,
      );
    }).toList();
  }
}

class _CollapsedItem {
  _CollapsedItem({
    required this.name,
    required this.note,
    required this.quantity,
    required this.total,
    required this.unitPrice,
  });

  final String name;
  final String? note;
  int quantity;
  int total;
  final int unitPrice;
}

class ReceiptCategoryHeader extends StatelessWidget {
  const ReceiptCategoryHeader({
    super.key,
    required this.label,
    required this.count,
    required this.subtotal,
    this.collapsed,
    this.onToggle,
    this.top = 6,
    this.fontSize = 13.5,
  });

  final String label;
  final int count;
  final int subtotal;

  /// Si no es null, el encabezado es plegable: muestra la flecha y responde
  /// al tap con [onToggle].
  final bool? collapsed;
  final VoidCallback? onToggle;

  /// Aire sobre el encabezado (6 en el tiquete de mesa, 10 en Cobro).
  final double top;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final header = Padding(
      padding: EdgeInsets.only(top: top, bottom: 4),
      child: Row(
        children: [
          Text(
            '${label.toUpperCase()} ($count)',
            style: AppTextStyles.receiptBodyBold.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: fontSize,
            ),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: DashedDivider(padding: EdgeInsets.zero, dashWidth: 4, dashGap: 4),
          ),
          const SizedBox(width: 8),
          Text(
            subtotal.toCop,
            style: AppTextStyles.receiptBodyBold.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: fontSize,
            ),
          ),
          if (collapsed != null) ...[
            const SizedBox(width: 4),
            AnimatedRotation(
              turns: collapsed! ? -0.25 : 0,
              duration: const Duration(milliseconds: 180),
              child: Icon(
                LucideIcons.chevronDown,
                size: 16,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );

    if (onToggle == null) return header;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onToggle,
      child: header,
    );
  }
}

// ── Footer TOTAL / pagado / SALDO ──────────────────────────────────────────────

class ReceiptFooter extends StatelessWidget {
  const ReceiptFooter({super.key, required this.items, this.showThanks = false});

  final List<OrderItemEntity> items;
  final bool showThanks;

  @override
  Widget build(BuildContext context) {
    final total = receiptTotal(items);
    final paid = receiptPaid(items);
    final saldo = total - paid;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FooterRow(label: 'TOTAL', value: total.toCop, bold: true),
        if (paid > 0)
          _FooterRow(
            label: 'pagado',
            value: '-${paid.toCop}',
            color: AppColors.secondaryDark,
          ),
        if (paid > 0)
          _FooterRow(
            label: 'SALDO',
            value: saldo.toCop,
            bold: true,
            color: saldo == 0 ? AppColors.secondaryDark : Theme.of(context).colorScheme.onSurface,
          ),
        if (showThanks) ...[
          const SizedBox(height: 12),
          Text(
            '¡gracias por venir!',
            style: AppTextStyles.receiptSmall
                .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }
}

class _FooterRow extends StatelessWidget {
  const _FooterRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.color,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final style = (bold ? AppTextStyles.receiptTotal : AppTextStyles.receiptBody)
        .copyWith(color: color, letterSpacing: 0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(value, style: style),
        ],
      ),
    );
  }
}

// ── Utilidad de estado ─────────────────────────────────────────────────────────

Color? _statusColor(BuildContext context, OrderItemEntity it) {
  if (it.isPaid) return AppColors.secondary; // pagado
  if (it.isActive) return AppColors.statusOrange; // pendiente en cocina
  return AppColors.statusBlue; // entregado sin pagar
}

/// Construye el texto plano del tiquete para compartir.
String buildReceiptText({
  required String barName,
  required int tableNumber,
  String? apodo,
  required DateTime openedAt,
  required List<OrderItemEntity> items,
  required bool grouped,
}) {
  final b = StringBuffer();
  final consumed = consumedItems(items);
  b.writeln(barName.toUpperCase());
  final opened = DateFormat('HH:mm', 'es_CO').format(openedAt);
  b.writeln(
      'Mesa $tableNumber${apodo != null && apodo.isNotEmpty ? ' "$apodo"' : ''} · abierta $opened');
  b.writeln('------------------------------');

  if (grouped) {
    final byCat = <String, List<OrderItemEntity>>{};
    for (final it in consumed) {
      byCat.putIfAbsent(it.menuCategoryOrOther, () => []).add(it);
    }
    final cats = byCat.keys.toList()
      ..sort((a, b) => categorySortIndex(a).compareTo(categorySortIndex(b)));
    for (final cat in cats) {
      final catItems = byCat[cat]!;
      final count = catItems.fold(0, (s, i) => s + i.quantity);
      final sub = catItems.fold(0, (s, i) => s + i.lineTotal);
      b.writeln('${cat.toUpperCase()} ($count)  ${sub.toCop}');
      final map = <String, _CollapsedItem>{};
      for (final it in catItems) {
        final key = '${it.productName}|||${it.note ?? ''}';
        final existing = map[key];
        if (existing == null) {
          map[key] = _CollapsedItem(
            name: it.productName,
            note: it.note,
            quantity: it.quantity,
            total: it.lineTotal,
            unitPrice: it.price,
          );
        } else {
          existing.quantity += it.quantity;
          existing.total += it.lineTotal;
        }
      }
      for (final e in map.values) {
        b.writeln('  ${e.quantity}× ${e.name}  ${e.total.toCop}');
        if (e.note != null && e.note!.trim().isNotEmpty) {
          b.writeln('    ↳ ${e.note!.trim()}');
        }
      }
    }
  } else {
    final blocks = <String, List<OrderItemEntity>>{};
    for (final it in consumed) {
      final key = DateFormat('HH:mm', 'es_CO').format(it.orderedAt);
      blocks.putIfAbsent(key, () => []).add(it);
    }
    for (final entry in blocks.entries) {
      b.writeln(entry.key);
      for (final it in entry.value) {
        b.writeln('  ${it.quantity}× ${it.productName}  ${it.lineTotal.toCop}');
        if (it.note != null && it.note!.trim().isNotEmpty) {
          b.writeln('    ↳ ${it.note!.trim()}');
        }
      }
    }
  }

  b.writeln('------------------------------');
  final total = receiptTotal(items);
  final paid = receiptPaid(items);
  b.writeln('TOTAL  ${total.toCop}');
  if (paid > 0) {
    b.writeln('pagado  -${paid.toCop}');
    b.writeln('SALDO  ${(total - paid).toCop}');
  }
  return b.toString();
}

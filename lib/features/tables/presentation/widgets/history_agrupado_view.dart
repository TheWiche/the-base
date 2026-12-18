import 'package:flutter/material.dart';

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/pwa_formatters.dart';
import '../../../../core/widgets/receipt_widgets.dart';
import '../../../orders/domain/entities/order_item_entity.dart';
import '../../../payments/domain/entities/payment_receipt_entity.dart';

/// Producto consolidado por nombre y precio (`GroupedProduct` de la PWA).
class HistoryGroupedProduct {
  HistoryGroupedProduct({
    required this.name,
    required this.menuCategory,
    required this.unitPrice,
    required this.qty,
    required this.subtotal,
  });

  final String name;
  final String menuCategory;
  final int unitPrice;
  int qty;
  int subtotal;
}

/// Agrupa los ítems no cancelados por producto+precio y los ordena por la
/// categoría del menú y luego por nombre (`groupProducts` de la PWA).
List<HistoryGroupedProduct> groupHistoryProducts(
  List<OrderItemEntity> activeItems,
  List<String> categoryOrder,
) {
  int idx(String c) {
    final i = categoryOrder.indexOf(c);
    return i == -1 ? 9999 : i;
  }

  final map = <String, HistoryGroupedProduct>{};
  for (final item in activeItems) {
    final key = '${item.productName}__${item.price}';
    final existing = map[key];
    if (existing != null) {
      existing.qty += item.quantity;
      existing.subtotal += item.lineTotal;
    } else {
      map[key] = HistoryGroupedProduct(
        name: item.productName,
        menuCategory: item.menuCategory ?? 'Otros',
        unitPrice: item.price,
        qty: item.quantity,
        subtotal: item.lineTotal,
      );
    }
  }
  return map.values.toList()
    ..sort((a, b) {
      final ci = idx(a.menuCategory) - idx(b.menuCategory);
      return ci != 0 ? ci : compareEs(a.name, b.name);
    });
}

/// "Modo Agrupado": consumo consolidado, cancelados, total y métodos de pago
/// (`GroupedConsumption` de la PWA).
class HistoryAgrupadoView extends StatelessWidget {
  const HistoryAgrupadoView({
    super.key,
    required this.items,
    required this.payments,
    required this.categoryOrder,
  });

  final List<OrderItemEntity> items;
  final List<PaymentReceiptEntity> payments;
  final List<String> categoryOrder;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final soft = scheme.onSurfaceVariant;
    final active = items.where((i) => !i.isCancelled).toList();
    final cancelled = items.where((i) => i.isCancelled).toList();
    final grouped = groupHistoryProducts(active, categoryOrder);
    final totalAccount = active.fold<int>(0, (s, i) => s + i.lineTotal);
    final totalPaid = payments.fold<int>(0, (s, p) => s + p.netReceived);
    final dark = Theme.of(context).brightness == Brightness.dark;

    TextStyle title(Color color) => TextStyle(
          fontFamily: 'SpaceMono',
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.55,
          color: color,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text('CONSUMO AGRUPADO', style: title(soft)),
        ),
        if (grouped.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'Sin productos activos en esta mesa.',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'SpaceMono', fontSize: 13, color: soft),
            ),
          )
        else
          for (var i = 0; i < grouped.length; i++) ...[
            if (i > 0) const SizedBox(height: 4),
            ReceiptRow(
                label: '${grouped[i].qty}x ${grouped[i].name}', value: grouped[i].subtotal.toCop),
          ],
        if (cancelled.isNotEmpty) ...[
          const DashedDivider(padding: EdgeInsets.symmetric(vertical: 10)),
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text('CANCELADOS (${cancelled.length})', style: title(AppColors.statusRed)),
          ),
          for (final it in cancelled)
            Opacity(
              opacity: 0.65,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        '${it.quantity}x ${it.productName}',
                        style: const TextStyle(
                          fontFamily: 'SpaceMono',
                          fontSize: 12.5,
                          color: AppColors.statusRed,
                          decoration: TextDecoration.lineThrough,
                          decorationColor: AppColors.statusRed,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      it.lineTotal.toCop,
                      style: const TextStyle(
                        fontFamily: 'SpaceMono',
                        fontSize: 12.5,
                        color: AppColors.statusRed,
                        decoration: TextDecoration.lineThrough,
                        decorationColor: AppColors.statusRed,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
        const DashedDivider(padding: EdgeInsets.symmetric(vertical: 12)),
        ReceiptRow(label: 'TOTAL CUENTA', value: totalAccount.toCop, bold: true),
        const DashedDivider(padding: EdgeInsets.symmetric(vertical: 12)),
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text('MÉTODOS DE PAGO UTILIZADOS', style: title(soft)),
        ),
        if (payments.isEmpty)
          Text(
            'Sin pagos registrados.',
            style: TextStyle(fontFamily: 'SpaceMono', fontSize: 12, color: soft),
          )
        else
          for (var i = 0; i < payments.length; i++) ...[
            if (i > 0) const SizedBox(height: 4),
            ReceiptRow(
              label:
                  '${formatTimeHHmm(payments[i].paidAt)} · ${payments[i].paymentMethod == PaymentMethod.cash ? 'Efectivo' : 'Transferencia'}',
              value: payments[i].netReceived.toCop,
            ),
            if (payments[i].tipAmount > 0)
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Text(
                  '+ Propina incluida: ${payments[i].tipAmount.toCop}',
                  style: const TextStyle(
                    fontFamily: 'SpaceMono',
                    fontSize: 11,
                    color: AppColors.statusGreen,
                  ),
                ),
              ),
          ],
        const DashedDivider(),
        ReceiptRow(
          label: 'Total Pagado',
          value: totalPaid.toCop,
          bold: true,
          color: AppColors.statusGreen,
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.statusGreen.withValues(alpha: dark ? 0.16 : 0.2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Text(
            'CUENTA CERRADA Y LIQUIDADA',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'SpaceMono',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: AppColors.statusGreen,
            ),
          ),
        ),
      ],
    );
  }
}

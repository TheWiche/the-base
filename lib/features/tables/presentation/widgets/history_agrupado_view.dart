import 'package:flutter/material.dart';
import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/receipt_widgets.dart';
import '../../../orders/domain/entities/order_item_entity.dart';
import '../../../payments/domain/entities/payment_receipt_entity.dart';
import '../../domain/entities/table_session_entity.dart';

class HistoryAgrupadoHistoryView extends StatelessWidget {
  const HistoryAgrupadoHistoryView({
    super.key,
    required this.session,
    required this.items,
    required this.payments,
  });

  final TableSessionEntity? session;
  final List<OrderItemEntity> items;
  final List<PaymentReceiptEntity> payments;

  @override
  Widget build(BuildContext context) {
    final activeItems = items.where((i) => !i.isCancelled).toList();
    final cancelledItems = items.where((i) => i.isCancelled).toList();

    final totalBill = activeItems.fold<int>(0, (s, i) => s + i.lineTotal);

    // Consolidación de productos idénticos
    final Map<String, ({String name, String? note, int quantity, int lineTotal, int unitPrice})>
        consolidated = {};
    for (final it in activeItems) {
      final key = '${it.productName}|||${it.note ?? ""}';
      if (!consolidated.containsKey(key)) {
        consolidated[key] = (
          name: it.productName,
          note: it.note,
          quantity: it.quantity,
          lineTotal: it.lineTotal,
          unitPrice: it.price,
        );
      } else {
        final prev = consolidated[key]!;
        consolidated[key] = (
          name: prev.name,
          note: prev.note,
          quantity: prev.quantity + it.quantity,
          lineTotal: prev.lineTotal + it.lineTotal,
          unitPrice: prev.unitPrice,
        );
      }
    }

    // Totales por método de pago
    final cashTotal = payments
        .where((p) => p.paymentMethod == PaymentMethod.cash)
        .fold<int>(0, (s, p) => s + p.netReceived);

    final transferPayments =
        payments.where((p) => p.paymentMethod == PaymentMethod.transfer).toList();
    final transferTotal = transferPayments.fold<int>(0, (s, p) => s + p.netReceived);

    final totalPaid = payments.fold<int>(0, (s, p) => s + p.netReceived);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Productos consolidados ──────────────────────────────────
        Text(
          'PRODUCTOS CONSUMIDOS',
          style: AppTextStyles.receiptSmall.copyWith(
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 6),

        for (final item in consolidated.values)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${item.quantity}× ${item.name}',
                        style: AppTextStyles.receiptBody.copyWith(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (item.note != null && item.note!.isNotEmpty)
                        Text(
                          '↳ ${item.note}',
                          style: AppTextStyles.receiptSmall.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                    ],
                  ),
                ),
                Text(
                  item.lineTotal.toCop,
                  style: AppTextStyles.receiptBodyBold.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),

        // ── Cancelados (si hubo) ────────────────────────────────────
        if (cancelledItems.isNotEmpty) ...[
          const DashedDivider(padding: EdgeInsets.symmetric(vertical: 8)),
          Text(
            'CANCELADOS (${cancelledItems.length})',
            style: AppTextStyles.receiptSmall.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.statusRed,
            ),
          ),
          const SizedBox(height: 4),
          for (final c in cancelledItems)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${c.quantity}× ${c.productName}',
                      style: AppTextStyles.receiptSmall.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                  ),
                  Text(
                    c.lineTotal.toCop,
                    style: AppTextStyles.receiptSmall.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                ],
              ),
            ),
        ],

        const DashedDivider(padding: EdgeInsets.symmetric(vertical: 10)),

        // ── Total de la cuenta ──────────────────────────────────────
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'TOTAL CUENTA',
              style: AppTextStyles.receiptTitle.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 16,
              ),
            ),
            Text(
              totalBill.toCop,
              style: AppTextStyles.receiptTitle.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 18,
              ),
            ),
          ],
        ),

        const DashedDivider(padding: EdgeInsets.symmetric(vertical: 10)),

        // ── Métodos de pago utilizados ──────────────────────────────
        Text(
          'MÉTODOS DE PAGO UTILIZADOS',
          style: AppTextStyles.receiptSmall.copyWith(
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 6),

        if (cashTotal > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Efectivo:',
                    style: AppTextStyles.receiptBody
                        .copyWith(color: Theme.of(context).colorScheme.onSurface)),
                Text(cashTotal.toCop,
                    style: AppTextStyles.receiptBodyBold.copyWith(color: AppColors.statusGreen)),
              ],
            ),
          ),

        if (transferTotal > 0) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Transferencias:',
                    style: AppTextStyles.receiptBody
                        .copyWith(color: Theme.of(context).colorScheme.onSurface)),
                Text(transferTotal.toCop,
                    style: AppTextStyles.receiptBodyBold.copyWith(color: AppColors.statusBlue)),
              ],
            ),
          ),
          for (final tp in transferPayments)
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 1, bottom: 2),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '↳ ${tp.transferMethod != null ? tp.transferMethod!.displayLabel : "Transferencia"}',
                    style: AppTextStyles.receiptSmall
                        .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                  Text(
                    tp.netReceived.toCop,
                    style: AppTextStyles.receiptSmall
                        .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
        ],

        if (payments.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              'No se registraron recibos de pago detallados.',
              style: AppTextStyles.receiptSmall
                  .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ),

        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Total Pagado:',
                style: AppTextStyles.receiptBodyBold
                    .copyWith(color: Theme.of(context).colorScheme.onSurface)),
            Text(totalPaid.toCop,
                style: AppTextStyles.receiptBodyBold.copyWith(color: AppColors.statusGreen)),
          ],
        ),

        const DashedDivider(padding: EdgeInsets.symmetric(vertical: 10)),

        // ── Pie con mensaje legal / de auditoría ─────────────────────
        Center(
          child: Column(
            children: [
              Text(
                'CUENTA CERRADA Y LIQUIDADA',
                style: AppTextStyles.receiptSmall.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.statusGreen,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Visor inmutable para auditoría del mesero',
                style: AppTextStyles.receiptSmall.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Modo Cronológico: Línea de tiempo de eventos paso a paso ─────────────────

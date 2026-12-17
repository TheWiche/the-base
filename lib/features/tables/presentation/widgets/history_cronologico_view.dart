import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../orders/domain/entities/order_item_entity.dart';
import '../../../payments/domain/entities/payment_receipt_entity.dart';
import '../../domain/entities/table_session_entity.dart';

sealed class HistoryTimelineEvent {
  DateTime get timestamp;
}

class HistoryAperturaEvent extends HistoryTimelineEvent {
  HistoryAperturaEvent({required this.timestamp, required this.tableNumber, this.apodo});
  @override
  final DateTime timestamp;
  final int tableNumber;
  final String? apodo;
}

class HistoryItemAddedEvent extends HistoryTimelineEvent {
  HistoryItemAddedEvent({required this.item});
  final OrderItemEntity item;
  @override
  DateTime get timestamp => item.orderedAt;
}

class HistoryItemCancelledEvent extends HistoryTimelineEvent {
  HistoryItemCancelledEvent({required this.item});
  final OrderItemEntity item;
  @override
  DateTime get timestamp => item.orderedAt;
}

class HistoryPaymentEvent extends HistoryTimelineEvent {
  HistoryPaymentEvent({required this.payment});
  final PaymentReceiptEntity payment;
  @override
  DateTime get timestamp => payment.paidAt;
}

class HistoryCierreEvent extends HistoryTimelineEvent {
  HistoryCierreEvent({required this.timestamp, this.code});
  @override
  final DateTime timestamp;
  final String? code;
}

class HistoryCronologicoHistoryView extends StatelessWidget {
  const HistoryCronologicoHistoryView({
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
    final events = <HistoryTimelineEvent>[];

    if (session != null) {
      events.add(HistoryAperturaEvent(
        timestamp: session!.openedAt,
        tableNumber: session!.tableNumber,
        apodo: session!.apodo,
      ));
    }

    for (final it in items) {
      if (it.isCancelled) {
        events.add(HistoryItemCancelledEvent(item: it));
      } else {
        events.add(HistoryItemAddedEvent(item: it));
      }
    }

    for (final p in payments) {
      events.add(HistoryPaymentEvent(payment: p));
    }

    if (session?.closedAt != null) {
      events.add(HistoryCierreEvent(
        timestamp: session!.closedAt!,
        code: session!.verificationCode,
      ));
    }

    // Ordenar cronológicamente ascendente
    events.sort((a, b) => a.timestamp.compareTo(b.timestamp));

    final timeFormat = DateFormat('HH:mm', 'es_CO');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'LÍNEA DE TIEMPO (EVENTOS PASO A PASO)',
          style: AppTextStyles.receiptSmall.copyWith(
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 10),
        for (int i = 0; i < events.length; i++)
          _buildTimelineRow(context, events[i], timeFormat, isLast: i == events.length - 1),
      ],
    );
  }

  Widget _buildTimelineRow(
    BuildContext context,
    HistoryTimelineEvent event,
    DateFormat timeFormat, {
    required bool isLast,
  }) {
    final timeStr = timeFormat.format(event.timestamp);

    final (IconData icon, Color iconColor, String title, String? subtitle, String? amount) =
        switch (event) {
      HistoryAperturaEvent(:final tableNumber, :final apodo) => (
          LucideIcons.doorOpen,
          AppColors.primary,
          'Apertura de Mesa $tableNumber',
          apodo != null && apodo.isNotEmpty ? '"$apodo"' : null,
          null,
        ),
      HistoryItemAddedEvent(:final item) => (
          LucideIcons.shoppingBag,
          Theme.of(context).colorScheme.onSurface,
          '${item.quantity}× ${item.productName}',
          item.note != null && item.note!.isNotEmpty ? '↳ ${item.note}' : null,
          item.lineTotal.toCop,
        ),
      HistoryItemCancelledEvent(:final item) => (
          LucideIcons.circleX,
          AppColors.statusRed,
          'Cancelado: ${item.quantity}× ${item.productName}',
          null,
          '-${item.lineTotal.toCop}',
        ),
      HistoryPaymentEvent(:final payment) => (
          payment.paymentMethod == PaymentMethod.transfer
              ? LucideIcons.smartphone
              : LucideIcons.banknote,
          AppColors.statusGreen,
          payment.isGeneralAdvance ? 'Abono Parcial' : 'Pago',
          '${payment.paymentMethod == PaymentMethod.transfer ? (payment.transferMethod != null ? payment.transferMethod!.displayLabel : "Transferencia") : "Efectivo"}${payment.verificationCode != null ? " · Recibo: ${payment.verificationCode}" : ""}',
          payment.netReceived.toCop,
        ),
      HistoryCierreEvent(:final code) => (
          LucideIcons.circleCheck,
          AppColors.statusGreen,
          'Cierre de Mesa y Liquidación',
          code != null && code.isNotEmpty ? 'Factura: $code' : null,
          null,
        ),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Hora
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.paperLine.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              timeStr,
              style: AppTextStyles.receiptSmall.copyWith(
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Ícono
          Icon(icon, size: 16, color: iconColor),
          const SizedBox(width: 8),

          // Descripción y subtítulo
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTextStyles.receiptBody.copyWith(
                    fontWeight: FontWeight.w600,
                    color: event is HistoryItemCancelledEvent
                        ? AppColors.statusRed
                        : Theme.of(context).colorScheme.onSurface,
                    decoration:
                        event is HistoryItemCancelledEvent ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle,
                    style: AppTextStyles.receiptSmall.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
              ],
            ),
          ),

          // Monto
          if (amount != null)
            Text(
              amount,
              style: AppTextStyles.receiptBodyBold.copyWith(
                color: event is HistoryItemCancelledEvent
                    ? AppColors.statusRed
                    : (event is HistoryPaymentEvent
                        ? AppColors.statusGreen
                        : Theme.of(context).colorScheme.onSurface),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Estado vacío ───────────────────────────────────────────────────────────────

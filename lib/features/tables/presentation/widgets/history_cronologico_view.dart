import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/pwa_formatters.dart';
import '../../../orders/domain/entities/order_item_entity.dart';
import '../../../payments/domain/entities/payment_receipt_entity.dart';
import '../../domain/entities/table_session_entity.dart';

enum HistoryEventKind { apertura, itemAdded, itemCancelled, payment, cierre }

/// Evento de la bitácora de una mesa (`TimelineEvent` de la PWA).
class HistoryEvent {
  const HistoryEvent(this.kind, this.timestamp, {this.item, this.payment});

  final HistoryEventKind kind;
  final DateTime timestamp;
  final OrderItemEntity? item;
  final PaymentReceiptEntity? payment;
}

/// Apertura, ítems, cancelaciones, pagos y cierre en orden cronológico
/// (`buildTimeline` de la PWA). La cancelación va 1 ms después del ítem.
List<HistoryEvent> buildHistoryTimeline(
  TableSessionEntity session,
  List<OrderItemEntity> items,
  List<PaymentReceiptEntity> payments,
) {
  final list = <HistoryEvent>[HistoryEvent(HistoryEventKind.apertura, session.openedAt)];
  for (final it in items) {
    list.add(HistoryEvent(HistoryEventKind.itemAdded, it.orderedAt, item: it));
    if (it.isCancelled) {
      list.add(
        HistoryEvent(
          HistoryEventKind.itemCancelled,
          it.orderedAt.add(const Duration(milliseconds: 1)),
          item: it,
        ),
      );
    }
  }
  for (final p in payments) {
    list.add(HistoryEvent(HistoryEventKind.payment, p.paidAt, payment: p));
  }
  if (session.closedAt != null) {
    list.add(HistoryEvent(HistoryEventKind.cierre, session.closedAt!));
  }
  // `List.sort` no es estable: el índice original desempata.
  final indexed = [for (var i = 0; i < list.length; i++) (i, list[i])]..sort((a, b) {
      final c = a.$2.timestamp.compareTo(b.$2.timestamp);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  return [for (final e in indexed) e.$2];
}

/// "Modo Cronológico" (`TimelineLog` de la PWA).
class HistoryCronologicoView extends StatelessWidget {
  const HistoryCronologicoView({super.key, required this.events});

  final List<HistoryEvent> events;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final soft = scheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'BITÁCORA CRONOLÓGICA',
            style: TextStyle(
              fontFamily: 'SpaceMono',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.55,
              color: soft,
            ),
          ),
          for (final ev in events) ...[
            const SizedBox(height: 10),
            _EventRow(event: ev),
          ],
        ],
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event});

  final HistoryEvent event;

  static const _green = AppColors.statusGreen;
  static const _red = AppColors.statusRed;

  TextStyle _mono(double size, {Color? color, FontWeight? weight, TextDecoration? deco}) =>
      TextStyle(
        fontFamily: 'SpaceMono',
        fontSize: size,
        color: color,
        fontWeight: weight,
        decoration: deco,
        decorationColor: color,
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = scheme.onSurface;
    final soft = scheme.onSurfaceVariant;
    final time = formatTimeHHmm(event.timestamp);
    final item = event.item;
    final payment = event.payment;

    switch (event.kind) {
      case HistoryEventKind.apertura:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(time, style: _mono(12.5, color: soft, weight: FontWeight.w700)),
            const SizedBox(width: 10),
            Text('Mesa abierta', style: _mono(12.5, color: ink, weight: FontWeight.w700)),
          ],
        );
      case HistoryEventKind.cierre:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(time, style: _mono(12.5, color: _green, weight: FontWeight.w700)),
            const SizedBox(width: 10),
            Text(
              'Cuenta cerrada y liquidada',
              style: _mono(12.5, color: _green, weight: FontWeight.w700),
            ),
          ],
        );
      case HistoryEventKind.itemAdded:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(time, style: _mono(12.5, color: soft, weight: FontWeight.w700)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '+${item!.quantity}x ${item.productName}',
                          style: _mono(12.5, color: ink),
                        ),
                        if (item.note != null && item.note!.isNotEmpty)
                          Text(
                            'Nota: ${item.note}',
                            style: _mono(11, color: soft).copyWith(fontStyle: FontStyle.italic),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(item.lineTotal.toCop, style: _mono(12.5, color: ink)),
          ],
        );
      case HistoryEventKind.itemCancelled:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Row(
                children: [
                  const Icon(LucideIcons.circleX, size: 13, color: _red),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Cancelado: ${item!.quantity}x ${item.productName}',
                      style: _mono(12, color: _red),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              item.lineTotal.toCop,
              style: _mono(12, color: _red, deco: TextDecoration.lineThrough),
            ),
          ],
        );
      case HistoryEventKind.payment:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(time, style: _mono(12.5, color: _green, weight: FontWeight.w700)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Pago ${payment!.paymentMethod == PaymentMethod.cash ? 'Efectivo' : 'Transferencia'}',
                      style: _mono(12.5, color: _green),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              payment.netReceived.toCop,
              style: _mono(12.5, color: _green, weight: FontWeight.w700),
            ),
          ],
        );
    }
  }
}

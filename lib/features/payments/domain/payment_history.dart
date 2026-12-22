import '../../orders/domain/entities/order_item_entity.dart';
import 'entities/payment_receipt_entity.dart';

/// Who paid what, product by product (`domain/paymentHistory.ts` de la PWA).
/// Pure functions: no database, no UI.

class HistoryProduct {
  const HistoryProduct({required this.name, required this.qty, required this.subtotal});

  final String name;
  final int qty;
  final int subtotal;
}

class HistoryProducts {
  const HistoryProducts({required this.products, required this.total});

  final List<HistoryProduct> products;
  final int total;
}

class PaymentHistoryEntry {
  const PaymentHistoryEntry({
    required this.payment,
    required this.net,
    required this.payer,
    required this.isAdvance,
    required this.products,
    required this.coveredTotal,
  });

  final PaymentReceiptEntity payment;

  /// Money that actually stayed in the till: paid minus change.
  final int net;
  final String? payer;
  final bool isAdvance;
  final List<HistoryProduct> products;

  /// Value of the products this payment covered.
  final int coveredTotal;
}

class PaymentHistory {
  const PaymentHistory({
    required this.entries,
    required this.pending,
    required this.unassigned,
    required this.totalPaid,
  });

  /// Oldest first, so the table reads like it was lived.
  final List<PaymentHistoryEntry> entries;

  /// Products still owed.
  final HistoryProducts pending;

  /// Products marked paid but not tied to a specific receipt (table settled by total).
  final HistoryProducts unassigned;
  final int totalPaid;
}

HistoryProducts _collapse(List<OrderItemEntity> lines, List<String> categoryOrder) {
  final map = <String, ({String name, int qty, int subtotal, String cat})>{};
  for (final it in lines) {
    final key = '${it.productName}__${it.price}';
    final value = it.price * it.quantity;
    final existing = map[key];
    map[key] = existing == null
        ? (name: it.productName, qty: it.quantity, subtotal: value, cat: it.menuCategory ?? 'Otros')
        : (
            name: existing.name,
            qty: existing.qty + it.quantity,
            subtotal: existing.subtotal + value,
            cat: existing.cat,
          );
  }
  int sortIndex(String category) {
    final i = categoryOrder.indexOf(category);
    return i == -1 ? 9999 : i;
  }

  final sorted = map.values.toList()
    ..sort((a, b) {
      final byCategory = sortIndex(a.cat).compareTo(sortIndex(b.cat));
      return byCategory != 0 ? byCategory : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  final products = [
    for (final p in sorted) HistoryProduct(name: p.name, qty: p.qty, subtotal: p.subtotal),
  ];
  return HistoryProducts(
    products: products,
    total: products.fold(0, (sum, p) => sum + p.subtotal),
  );
}

/// Who paid what, product by product, in the order it happened.
PaymentHistory buildPaymentHistory(
  List<OrderItemEntity> items,
  List<PaymentReceiptEntity> payments,
  List<String> categoryOrder,
) {
  final active = items.where((i) => !i.isCancelled).toList();
  final byReceipt = <int, List<OrderItemEntity>>{};
  for (final it in active) {
    final receiptId = it.paymentReceiptId;
    if (it.isPaid && receiptId != null) {
      byReceipt.putIfAbsent(receiptId, () => []).add(it);
    }
  }
  final known = {for (final p in payments) p.id};

  final ordered = [...payments]..sort((a, b) => a.paidAt.compareTo(b.paidAt));
  final entries = [
    for (final payment in ordered)
      () {
        final covered = _collapse(byReceipt[payment.id] ?? const [], categoryOrder);
        final payer = payment.note?.trim();
        return PaymentHistoryEntry(
          payment: payment,
          net: payment.amountPaid - payment.changeGiven,
          payer: (payer == null || payer.isEmpty) ? null : payer,
          isAdvance: payment.isGeneralAdvance || covered.products.isEmpty,
          products: covered.products,
          coveredTotal: covered.total,
        );
      }(),
  ];

  return PaymentHistory(
    entries: entries,
    pending: _collapse(active.where((i) => !i.isPaid).toList(), categoryOrder),
    unassigned: _collapse(
      active
          .where(
            (i) => i.isPaid && (i.paymentReceiptId == null || !known.contains(i.paymentReceiptId)),
          )
          .toList(),
      categoryOrder,
    ),
    totalPaid: entries.fold(0, (sum, e) => sum + e.net),
  );
}

/// Plain text for WhatsApp or the clipboard.
String paymentHistoryText(
  PaymentHistory history, {
  required String Function(int amount) money,
  required String Function(DateTime time) time,
}) {
  final lines = <String>['PAGOS DE LA MESA'];
  if (history.entries.isEmpty) lines.add('Sin pagos registrados.');
  for (final e in history.entries) {
    final method = e.payment.isCash ? 'Efectivo' : 'Transferencia';
    lines
      ..add('')
      ..add('${time(e.payment.paidAt)} · $method${e.payer != null ? ' · ${e.payer}' : ''}')
      ..add('  Pagó ${money(e.net)}');
    if (e.isAdvance) lines.add('  Abono sin productos asignados');
    for (final p in e.products) {
      lines.add('  ${p.qty}x ${p.name} ${money(p.subtotal)}');
    }
    if (e.payment.tipAmount > 0) lines.add('  Propina ${money(e.payment.tipAmount)}');
  }
  if (history.unassigned.products.isNotEmpty) {
    lines
      ..add('')
      ..add('PAGADO SIN DETALLE');
    for (final p in history.unassigned.products) {
      lines.add('  ${p.qty}x ${p.name} ${money(p.subtotal)}');
    }
  }
  if (history.pending.products.isNotEmpty) {
    lines
      ..add('')
      ..add('FALTA POR PAGAR ${money(history.pending.total)}');
    for (final p in history.pending.products) {
      lines.add('  ${p.qty}x ${p.name} ${money(p.subtotal)}');
    }
  }
  lines
    ..add('')
    ..add('TOTAL PAGADO ${money(history.totalPaid)}');
  return lines.join('\n');
}

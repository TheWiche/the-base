import 'dart:math';

import '../../orders/domain/entities/order_item_entity.dart';
import 'bar_link.dart';
import 'bar_tables.dart';

/// What this phone has for the bar.
final class BarSnapshot {
  const BarSnapshot({
    this.lines = const [],
    this.keyByItemId = const {},
    this.tables = const [],
  });

  final List<WireLine> lines;

  /// Line of the bar each pending order item belongs to.
  final Map<int, int> keyByItemId;

  final List<WireTable> tables;
}

/// Tables charged a moment ago may still have drinks to prepare.
const _justClosed = Duration(hours: 2);

/// What the bar has to know about this phone's orders and tables.
///
/// Charging part of a line splits its row in two (same order time, product, price
/// and note). The bar
/// must keep seeing one single line with all its units, so rows are joined back here and
/// identified by the oldest row, which is the original one.
BarSnapshot buildBarSnapshot({
  required List<BarSession> sessions,
  required List<OrderItemEntity> items,
  required List<BarPayment> payments,
  required DateTime now,
}) {
  final since = now.subtract(_justClosed);
  final tableBySession = {
    for (final s in sessions)
      if (s.closedAt?.isAfter(since) ?? true) s.id: s.number,
  };
  final paymentTimes = {
    for (final p in payments) (p.sessionId, p.paidAt.microsecondsSinceEpoch),
  };

  final groups = <(int, int, String, int, String), List<OrderItemEntity>>{};
  for (final item in items) {
    if (!tableBySession.containsKey(item.tableSessionId)) continue;
    final id = (
      item.tableSessionId,
      item.orderedAt.microsecondsSinceEpoch,
      item.productName,
      item.price,
      item.note ?? '',
    );
    (groups[id] ??= []).add(item);
  }

  final lines = <WireLine>[];
  final keyByItemId = <int, int>{};
  for (final rows in groups.values) {
    var pending = 0, paid = 0, cancelled = 0;
    final key = rows.map((r) => r.id).reduce(min);
    for (final row in rows) {
      final toBar = row.toBar;
      if (toBar == null) continue;
      if (row.isActive && toBar) {
        pending += row.quantity;
        keyByItemId[row.id] = key;
      } else if (row.isCancelled || row.isActive) {
        // Only noted down, or withdrawn: the server ignores it unless the bar had seen it.
        cancelled += row.quantity;
      } else if (toBar &&
          row.isPaid &&
          // Marked as delivered by the payment itself, not by the waiter.
          paymentTimes.contains((row.tableSessionId, row.deliveredAt?.microsecondsSinceEpoch))) {
        paid += row.quantity;
      }
    }

    final BarLineState state;
    final int quantity;
    if (pending > 0) {
      (state, quantity) = (BarLineState.pending, pending + paid);
    } else if (paid > 0) {
      (state, quantity) = (BarLineState.paid, paid);
    } else if (cancelled > 0) {
      (state, quantity) = (BarLineState.cancelled, cancelled);
    } else {
      continue;
    }

    final first = rows.first;
    final note = first.note?.trim() ?? '';
    lines.add(
      WireLine(
        key: key,
        table: tableBySession[first.tableSessionId]!,
        product: first.productName.trim(),
        quantity: quantity,
        price: first.price,
        note: note.isEmpty ? null : note,
        orderedAt: first.orderedAt.millisecondsSinceEpoch,
        state: state,
      ),
    );
  }
  lines.sort((a, b) {
    final byTime = a.orderedAt.compareTo(b.orderedAt);
    return byTime != 0 ? byTime : a.key.compareTo(b.key);
  });
  return BarSnapshot(
    lines: lines,
    keyByItemId: keyByItemId,
    tables: buildBarTables(sessions: sessions, items: items, payments: payments),
  );
}

/// Changes the bar has not received and would need to be told about.
int countUnsent(List<WireLine> current, List<WireLine> received) {
  final known = {for (final l in received) l.key: l};
  return current.where((l) {
    final old = known[l.key];
    if (old == null) return l.state != BarLineState.cancelled;
    return old.quantity != l.quantity ||
        old.note != l.note ||
        old.table != l.table ||
        // Being charged changes nothing for the bar.
        (old.state == BarLineState.cancelled) != (l.state == BarLineState.cancelled);
  }).length;
}

import 'dart:async';

import 'package:isar/isar.dart';

import '../../../core/database/isar_service.dart';
import '../../billing/data/models/payment_receipt.dart';
import '../../orders/data/models/order_item.dart';
import '../../orders/data/order_item_mapper.dart';
import '../../payments/domain/entities/payment_receipt_entity.dart';
import '../../tables/data/models/table_session.dart';
import '../../tables/domain/entities/table_session_entity.dart';
import '../domain/bar_snapshot.dart';
import '../domain/bar_tables.dart';

/// This phone's orders and tables as the bar sees them, again after every change in the database.
Stream<BarSnapshot> watchBarSnapshot() {
  late final StreamController<BarSnapshot> out;
  final subs = <StreamSubscription<void>>[];
  var reading = false;
  var again = false;

  Future<void> read() async {
    if (reading) {
      again = true;
      return;
    }
    reading = true;
    try {
      do {
        again = false;
        final snapshot = await readBarSnapshot();
        if (!out.isClosed) out.add(snapshot);
      } while (again && !out.isClosed);
    } catch (e, st) {
      if (!out.isClosed) out.addError(e, st);
    } finally {
      reading = false;
    }
  }

  out = StreamController<BarSnapshot>(
    onListen: () {
      final db = IsarService.db;
      for (final changes in [
        db.orderItems.watchLazy(),
        db.tableSessions.watchLazy(),
        db.paymentReceipts.watchLazy(),
      ]) {
        subs.add(changes.listen((_) => unawaited(read())));
      }
      unawaited(read());
    },
    onCancel: () async {
      for (final s in subs) {
        await s.cancel();
      }
      await out.close();
    },
  );
  return out.stream;
}

/// Read at once: a shift being closed must not look like tables that nobody paid.
Future<BarSnapshot> readBarSnapshot() => IsarService.read((db) async {
      final sessions = await db.tableSessions.where().findAll();
      final items = await db.orderItems.where().findAll();
      final receipts = await db.paymentReceipts.where().findAll();
      return buildBarSnapshot(
        sessions: sessions.map(_session).toList(),
        items: items.map((i) => i.toEntity()).toList(),
        payments: receipts.map(_payment).toList(),
        now: DateTime.now(),
      );
    });

BarSession _session(TableSession s) => (
      id: s.id,
      number: s.tableNumber,
      openedAt: s.openedAt,
      closedAt: s.status == TableStatus.closed ? s.closedAt ?? s.openedAt : null,
    );

BarPayment _payment(PaymentReceipt r) {
  const other = TransferMethod.other;
  final transfer = TransferMethod.values.elementAtOrNull(r.transferMethodIndex ?? other.index);
  return (
    id: r.id,
    sessionId: r.tableSessionId,
    paidAt: r.paidAt,
    amount: r.amountPaid - r.changeGiven,
    method:
        r.paymentMethod == PaymentMethod.cash ? PaymentMethod.cash.name : (transfer ?? other).name,
  );
}

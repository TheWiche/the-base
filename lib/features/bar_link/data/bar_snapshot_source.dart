import 'dart:async';

import 'package:isar/isar.dart';

import '../../../core/database/isar_service.dart';
import '../../billing/data/models/payment_receipt.dart';
import '../../orders/data/models/order_item.dart';
import '../../orders/data/order_item_mapper.dart';
import '../../tables/data/models/table_session.dart';
import '../../tables/domain/entities/table_session_entity.dart';
import '../domain/bar_snapshot.dart';

/// Tables charged a moment ago may still have drinks to prepare.
const _closedTable = Duration(hours: 2);

/// This phone's orders as the bar sees them, again after every change in the database.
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

Future<BarSnapshot> readBarSnapshot() => IsarService.read((db) async {
      final since = DateTime.now().subtract(_closedTable);
      final sessions = await db.tableSessions
          .filter()
          .not()
          .statusEqualTo(TableStatus.closed)
          .or()
          .closedAtGreaterThan(since)
          .findAll();
      if (sessions.isEmpty) return const BarSnapshot();
      final items = await db.orderItems
          .filter()
          .anyOf(sessions, (q, s) => q.tableSessionIdEqualTo(s.id))
          .findAll();
      final receipts = await db.paymentReceipts
          .filter()
          .anyOf(sessions, (q, s) => q.tableSessionIdEqualTo(s.id))
          .findAll();
      return buildBarSnapshot(
        tableBySession: {for (final s in sessions) s.id: s.tableNumber},
        items: items.map((i) => i.toEntity()),
        payments: receipts.map((r) => (sessionId: r.tableSessionId, paidAt: r.paidAt)),
      );
    });

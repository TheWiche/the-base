import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:isar/isar.dart';

import '../../../../core/database/isar_service.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/errors/result.dart';
import '../../../../core/services/table_counter_service.dart';
import '../../../base_management/data/models/waiter_base_transaction.dart';
import '../../../billing/data/models/payment_receipt.dart';
import '../../../orders/data/models/order_item.dart';
import '../../../shift_history/data/models/shift_snapshot.dart';
import '../../../tables/data/models/table_session.dart';
import '../../../tips/data/models/tip_entry.dart';
import '../../domain/entities/shift_report.dart';
import '../../domain/repositories/i_cierre_repository.dart';
import '../shift_closing_calculator.dart';

/// Isar-backed implementation of [ICierreRepository].
final class CierreRepositoryImpl implements ICierreRepository {
  CierreRepositoryImpl({TableCounterService? tableCounter})
      : _tableCounter = tableCounter ?? TableCounterService();

  final TableCounterService _tableCounter;

  Isar get _db => IsarService.db;

  Future<ShiftData> _readAll(Isar db) async => ShiftData(
        transactions: await db.waiterBaseTransactions.where().findAll(),
        sessions: await db.tableSessions.where().findAll(),
        items: await db.orderItems.where().findAll(),
        receipts: await db.paymentReceipts.where().findAll(),
        tips: await db.tips.where().findAll(),
      );

  @override
  Stream<ShiftReport> watchShiftReport() {
    late StreamController<ShiftReport> controller;
    final subs = <StreamSubscription<void>>[];

    Future<void> emit() async {
      try {
        final data = await _db.txn(() => _readAll(_db));
        if (!controller.isClosed) {
          controller.add(ShiftClosingCalculator.report(data));
        }
      } catch (e, st) {
        if (!controller.isClosed) controller.addError(e, st);
      }
    }

    controller = StreamController<ShiftReport>(
      onListen: () {
        subs.addAll([
          _db.waiterBaseTransactions.watchLazy(fireImmediately: true).listen((_) => emit()),
          _db.tableSessions.watchLazy().listen((_) => emit()),
          _db.orderItems.watchLazy().listen((_) => emit()),
          _db.paymentReceipts.watchLazy().listen((_) => emit()),
          _db.tips.watchLazy().listen((_) => emit()),
        ]);
      },
      onCancel: () async {
        for (final s in subs) {
          await s.cancel();
        }
      },
    );
    return controller.stream;
  }

  @override
  Future<Result<void>> finalizeShift() async {
    try {
      late final int snapshotId;
      await IsarService.write((db) async {
        // 1. Re-read EVERYTHING inside the transaction and validate again.
        final closing = ShiftClosingCalculator.prepare(await _readAll(db));

        // 2. Persist the snapshot BEFORE clearing.
        snapshotId = await db.shiftSnapshots.put(closing.snapshot);

        // 3. Clear all operational collections, keeping ShiftSnapshot intact.
        //    Products are static reference data (menu, agotados, CRUD edits):
        //    they are NOT wiped so they persist between shifts.
        await db.waiterBaseTransactions.clear();
        await db.tableSessions.clear();
        await db.orderItems.clear();
        await db.paymentReceipts.clear();
        await db.tips.clear();
      });

      // The next shift numbers its tables from 1 again.
      await _tableCounter.reset();

      debugPrint('[CierreRepo] Shift finalized and snapshot saved (id: $snapshotId).');
      return const Ok(null);
    } on ShiftClosingException catch (e, st) {
      return Err(BusinessRuleFailure(message: e.message, stackTrace: st));
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(
        DatabaseFailure(
          message: 'Error inesperado al finalizar jornada: $e',
          stackTrace: st,
        ),
      );
    }
  }
}

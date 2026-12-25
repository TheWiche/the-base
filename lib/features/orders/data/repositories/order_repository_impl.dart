import 'package:flutter/foundation.dart';
import 'package:isar/isar.dart';

import '../../../../core/database/isar_service.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/errors/result.dart';
import '../../../base_management/data/models/waiter_base_transaction.dart';
import '../../../base_management/domain/entities/base_transaction_entity.dart';
import '../../../base_management/domain/liquor_charges.dart';
import '../../../billing/data/models/payment_receipt.dart';
import '../../../tables/data/models/table_session.dart';
import '../../../tables/domain/entities/table_session_entity.dart';
import '../../domain/entities/order_item_entity.dart';
import '../../domain/entities/pending_radar_item.dart';
import '../../domain/repositories/i_order_repository.dart';
import '../models/order_item.dart';
import '../order_item_mapper.dart';

/// Isar-backed implementation of [IOrderRepository].
///
/// ── Atomicity contract ────────────────────────────────────────────────────────
/// Every write that enforces the liquor business rule opens a SINGLE Isar
/// [writeTxn] covering BOTH the [OrderItem] put AND the [WaiterBaseTransaction]
/// put. If Isar aborts mid-transaction, neither record is committed — preventing
/// the ghost debt scenario where a debt record exists without a corresponding item.
///
/// ── Stream assembly for El Radar ─────────────────────────────────────────────
/// [watchPendingRadarItems] monitors [orderItems.watchLazy], re-fetches all
/// pending items on every change, and enriches them with table context via an
/// in-memory join. The join is fast because Isar is in-process (no network).
final class OrderRepositoryImpl implements IOrderRepository {
  Isar get _db => IsarService.db;

  // ── Table session operations ───────────────────────────────────────────────

  @override
  Future<Result<TableSessionEntity>> openTable({
    required int tableNumber,
    String? apodo,
  }) async {
    try {
      final model = TableSession()
        ..tableNumber = tableNumber
        ..apodo = apodo
        ..status = TableStatus.open
        ..openedAt = DateTime.now();

      await IsarService.write((db) async {
        await db.tableSessions.put(model);
      });

      debugPrint('[OrderRepo] Table $tableNumber opened (id: ${model.id})');
      return Ok(model.toEntity());
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  @override
  Future<Result<List<TableSessionEntity>>> getActiveSessions() async {
    try {
      final models = await _db.tableSessions
          .filter()
          .statusEqualTo(TableStatus.open)
          .or()
          .statusEqualTo(TableStatus.partiallyPaid)
          .sortByTableNumber()
          .findAll();
      return Ok(models.map((m) => m.toEntity()).toList());
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  @override
  Stream<List<TableSessionEntity>> watchActiveSessions() {
    return _db.tableSessions.watchLazy(fireImmediately: true).asyncMap((_) async {
      final models = await _db.tableSessions
          .filter()
          .statusEqualTo(TableStatus.open)
          .or()
          .statusEqualTo(TableStatus.partiallyPaid)
          .sortByTableNumber()
          .findAll();
      return models.map((m) => m.toEntity()).toList();
    });
  }

  @override
  Future<Result<TableSessionEntity>> getSession(int sessionId) async {
    try {
      final model = await _db.tableSessions.get(sessionId);
      if (model == null) {
        return Err(
          NotFoundFailure(message: 'Sesión de mesa #$sessionId no encontrada.'),
        );
      }
      return Ok(model.toEntity());
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    }
  }

  @override
  Future<Result<TableSessionEntity>> renameApodo(
    int sessionId,
    String? newApodo,
  ) async {
    try {
      final model = await _db.tableSessions.get(sessionId);
      if (model == null) {
        return Err(
          NotFoundFailure(
            message: 'Sesión de mesa #$sessionId no encontrada.',
          ),
        );
      }
      final trimmed = newApodo?.trim();
      model.apodo = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
      await IsarService.write((db) async {
        await db.tableSessions.put(model);
      });
      debugPrint('[OrderRepo] Session $sessionId apodo → "${model.apodo}"');
      return Ok(model.toEntity());
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  // ── Order item operations ──────────────────────────────────────────────────

  @override
  Future<Result<OrderItemEntity>> addItem(AddItemParams params) async {
    try {
      // Verify the session exists and is active before writing.
      final session = await _db.tableSessions.get(params.tableSessionId);
      if (session == null) {
        return const Err(
          NotFoundFailure(
            message: 'Mesa no encontrada. Recarga y vuelve a intentarlo.',
          ),
        );
      }
      if (!session.status.isActive) {
        return const Err(
          BusinessRuleFailure(
            message: 'No se pueden agregar ítems a una mesa cerrada.',
          ),
        );
      }

      final now = DateTime.now();
      final orderModel = OrderItem()
        ..tableSessionId = params.tableSessionId
        ..productName = params.productName.trim()
        ..productCatalogId = params.productCatalogId
        ..price = params.price
        ..quantity = params.quantity
        ..category = params.category
        ..orderedAt = now
        ..status = OrderItemStatus.pending
        ..isPaid = false
        ..note = params.note?.trim().isEmpty ?? true ? null : params.note!.trim()
        ..menuCategory = params.menuCategory
        ..subcategory = params.subcategory
        ..toBar = params.toBar;

      // ── Atomic write: item + optional liquor adjustment ─────────────────
      await IsarService.write((db) async {
        // 1. Persist the order item.
        await db.orderItems.put(orderModel);

        // 2. Link the item to the session (Isar IsarLinks).
        session.orderItems.add(orderModel);
        await session.orderItems.save();

        // 3. LIQUOR RULE: if this is a liquor item, write the debt record
        //    in the SAME transaction so both commits are atomic.
        if (params.isLiquor) {
          final adjustment = WaiterBaseTransaction()
            ..type = TransactionType.liquorAdjustment
            ..amount = params.lineTotal
            ..timestamp = now
            ..note = '${params.productName} ×${params.quantity}';
          await db.waiterBaseTransactions.put(adjustment);

          debugPrint(
            '[OrderRepo] Liquor rule applied: '
            '+\$${params.lineTotal} debt for "${params.productName}"',
          );
        }
      });

      debugPrint(
        '[OrderRepo] Item added: "${params.productName}" '
        '×${params.quantity} to session ${params.tableSessionId}',
      );
      return Ok(orderModel.toEntity());
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  @override
  Future<Result<void>> repeatItems(
    int sessionId,
    List<AddItemParams> items,
  ) async {
    if (items.isEmpty) return const Ok(null);
    try {
      final session = await _db.tableSessions.get(sessionId);
      if (session == null) {
        return const Err(
          NotFoundFailure(
            message: 'Mesa no encontrada. Recarga y vuelve a intentarlo.',
          ),
        );
      }
      if (!session.status.isActive) {
        return const Err(
          BusinessRuleFailure(
            message: 'No se pueden agregar ítems a una mesa cerrada.',
          ),
        );
      }

      final now = DateTime.now();

      await IsarService.write((db) async {
        for (final params in items) {
          final note = params.note?.trim();
          final orderModel = OrderItem()
            ..tableSessionId = sessionId
            ..productName = params.productName.trim()
            ..productCatalogId = params.productCatalogId
            ..price = params.price
            ..quantity = params.quantity
            ..category = params.category
            ..orderedAt = now
            ..status = OrderItemStatus.pending
            ..isPaid = false
            ..note = (note == null || note.isEmpty) ? null : note
            ..menuCategory = params.menuCategory
            ..subcategory = params.subcategory
            ..toBar = params.toBar;

          await db.orderItems.put(orderModel);
          session.orderItems.add(orderModel);

          // LIQUOR RULE: each re-ordered liquor line books new debt atomically.
          if (params.isLiquor) {
            final adjustment = WaiterBaseTransaction()
              ..type = TransactionType.liquorAdjustment
              ..amount = params.lineTotal
              ..timestamp = now
              ..note = '${params.productName} ×${params.quantity}';
            await db.waiterBaseTransactions.put(adjustment);
          }
        }
        await session.orderItems.save();
      });

      debugPrint(
        '[OrderRepo] Repeated ${items.length} item(s) into session $sessionId',
      );
      return const Ok(null);
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  /// Books the debt change of a liquor line that is cancelled (negative) or
  /// restored (positive). Must run inside an open write transaction.
  Future<void> _putLiquorAdjustment(
    Isar db,
    OrderItem item, {
    required bool cancelled,
  }) async {
    final label = '${item.productName} ×${item.quantity}';
    final adjustment = WaiterBaseTransaction()
      ..type = TransactionType.liquorAdjustment
      ..amount = (cancelled ? -1 : 1) * item.price * item.quantity
      ..timestamp = DateTime.now()
      ..note = cancelled ? '$liquorCancelPrefix$label' : label;
    await db.waiterBaseTransactions.put(adjustment);
  }

  @override
  Future<Result<OrderItemEntity>> cancelItem(int itemId) async {
    try {
      final model = await _db.orderItems.get(itemId);
      if (model == null) {
        return Err(NotFoundFailure(message: 'Ítem #$itemId no encontrado.'));
      }

      // Idempotent: already cancelled → return current state, no write.
      if (model.status == OrderItemStatus.cancelled) {
        return Ok(model.toEntity());
      }

      // Guard: paid items cannot be cancelled.
      if (model.isPaid) {
        return const Err(
          BusinessRuleFailure(
            message: 'Este ítem ya fue pagado y no puede cancelarse.',
          ),
        );
      }

      model.status = OrderItemStatus.cancelled;

      await IsarService.write((db) async {
        await db.orderItems.put(model);
        // A cancelled bottle gives its debt back, in the same transaction.
        if (model.category == ProductCategory.liquor) {
          await _putLiquorAdjustment(db, model, cancelled: true);
        }
      });

      debugPrint('[OrderRepo] Item #$itemId cancelled.');
      return Ok(model.toEntity());
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  // ── Editing an item already on a table ─────────────────────────────────────

  /// Why [item] cannot be edited, or null when it can: on an open table, not
  /// paid, not cancelled.
  Future<Failure?> _editBlocker(OrderItem? item) async {
    if (item == null) return const NotFoundFailure(message: 'Ítem no encontrado.');
    if (item.status == OrderItemStatus.cancelled) {
      return const BusinessRuleFailure(message: 'Este ítem está cancelado.');
    }
    if (item.isPaid) {
      return const BusinessRuleFailure(
        message: 'Este ítem ya fue pagado y no puede modificarse.',
      );
    }
    final session = await _db.tableSessions.get(item.tableSessionId);
    if (session == null || session.status == TableStatus.closed) {
      return const BusinessRuleFailure(message: 'La mesa ya está cerrada.');
    }
    return null;
  }

  @override
  Future<Result<void>> changeItemQuantity(int itemId, int quantity, {bool? toBar}) async {
    if (quantity < 1) {
      return const Err(BusinessRuleFailure(message: 'La cantidad debe ser al menos 1.'));
    }
    try {
      final item = await _db.orderItems.get(itemId);
      final blocker = await _editBlocker(item);
      if (blocker != null) return Err(blocker);
      final line = item!;
      final diff = quantity - line.quantity;
      if (diff == 0) return const Ok(null);

      final now = DateTime.now();
      final session = await _db.tableSessions.get(line.tableSessionId);

      await IsarService.write((db) async {
        final otherChoice = toBar != null && toBar != line.toBar;
        if (diff > 0 && (line.status == OrderItemStatus.delivered || otherChoice)) {
          // Already served, or with another choice for the bar: the extra units
          // are a new order and must show up in Pedidos.
          final extra = OrderItem()
            ..tableSessionId = line.tableSessionId
            ..productName = line.productName
            ..productCatalogId = line.productCatalogId
            ..price = line.price
            ..quantity = diff
            ..category = line.category
            ..orderedAt = now
            ..status = OrderItemStatus.pending
            ..isPaid = false
            ..note = line.note
            ..menuCategory = line.menuCategory
            ..subcategory = line.subcategory
            ..toBar = toBar;
          extra.id = await db.orderItems.put(extra);
          extra.tableSession.value = session;
          await extra.tableSession.save();
        } else {
          line.quantity = quantity;
          await db.orderItems.put(line);
        }

        if (line.category == ProductCategory.liquor) {
          final label = '${line.productName} ×${diff.abs()}';
          await db.waiterBaseTransactions.put(
            WaiterBaseTransaction()
              ..type = TransactionType.liquorAdjustment
              ..amount = line.price * diff
              ..timestamp = now
              ..note = diff < 0 ? '$liquorCancelPrefix$label' : label,
          );
        }
      });

      debugPrint('[OrderRepo] Item #$itemId quantity → $quantity.');
      return const Ok(null);
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  @override
  Future<Result<void>> updateItemNote(int itemId, String note) async {
    try {
      final item = await _db.orderItems.get(itemId);
      final blocker = await _editBlocker(item);
      if (blocker != null) return Err(blocker);
      final clean = note.trim();
      item!.note = clean.isEmpty ? null : clean;
      await IsarService.write((db) async {
        await db.orderItems.put(item);
      });
      return const Ok(null);
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  @override
  Future<Result<void>> setItemToBar(int itemId, bool toBar) async {
    try {
      final item = await _db.orderItems.get(itemId);
      final blocker = await _editBlocker(item);
      if (blocker != null) return Err(blocker);
      if (item!.status != OrderItemStatus.pending) {
        return const Err(BusinessRuleFailure(message: 'Este producto ya fue entregado.'));
      }
      item.toBar = toBar;
      await IsarService.write((db) async {
        await db.orderItems.put(item);
      });
      return const Ok(null);
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  @override
  Future<Result<void>> moveItem(int itemId, int targetSessionId) async {
    try {
      final item = await _db.orderItems.get(itemId);
      final blocker = await _editBlocker(item);
      if (blocker != null) return Err(blocker);
      final target = await _db.tableSessions.get(targetSessionId);
      if (target == null) {
        return const Err(NotFoundFailure(message: 'Mesa no encontrada.'));
      }
      if (target.status == TableStatus.closed) {
        return const Err(BusinessRuleFailure(message: 'Esa mesa ya está cerrada.'));
      }
      final line = item!;
      await IsarService.write((db) async {
        line.tableSessionId = targetSessionId;
        await db.orderItems.put(line);
        // Billing totals are read through the session link, so move it too.
        line.tableSession.value = target;
        await line.tableSession.save();
      });
      debugPrint('[OrderRepo] Item #$itemId moved to session $targetSessionId.');
      return const Ok(null);
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  @override
  Future<Result<OrderItemEntity>> uncancelItem(int itemId) async {
    try {
      final model = await _db.orderItems.get(itemId);
      if (model == null) {
        return Err(NotFoundFailure(message: 'Ítem #$itemId no encontrado.'));
      }

      // Idempotent: not cancelled → nothing to undo.
      if (model.status != OrderItemStatus.cancelled) {
        return Ok(model.toEntity());
      }

      model.status = OrderItemStatus.pending;

      await IsarService.write((db) async {
        await db.orderItems.put(model);
        // Undoing the cancel owes the bottle again.
        if (model.category == ProductCategory.liquor) {
          await _putLiquorAdjustment(db, model, cancelled: false);
        }
      });

      debugPrint('[OrderRepo] Item #$itemId un-cancelled (Deshacer).');
      return Ok(model.toEntity());
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  @override
  Future<Result<void>> settleLiquorItem(int itemId) async {
    try {
      final model = await _db.orderItems.get(itemId);
      if (model == null) {
        return Err(NotFoundFailure(message: 'Ítem #$itemId no encontrado.'));
      }
      if (model.category != ProductCategory.liquor) {
        return const Err(BusinessRuleFailure(
          message: 'Solo las botellas de licor se pueden completar.',
        ));
      }
      if (model.isPaid) {
        return const Ok(null);
      }

      final now = DateTime.now();
      final lineTotal = model.price * model.quantity;

      await IsarService.write((db) async {
        // 1. Marca la botella como pagada/entregada (sale de la cuenta y del radar).
        model
          ..isPaid = true
          ..status = OrderItemStatus.delivered
          ..deliveredAt = model.deliveredAt ?? now;
        await db.orderItems.put(model);

        // 2. Contrapartida de deuda: reduce la deuda de licor (pass-through).
        //    NO se crea PaymentReceipt → no infla saldo/efectivo del mesero.
        final settlement = WaiterBaseTransaction()
          ..type = TransactionType.liquorSettlement
          ..amount = lineTotal
          ..timestamp = now
          ..note = '${model.productName} ×${model.quantity}';
        await db.waiterBaseTransactions.put(settlement);
      });

      debugPrint('[OrderRepo] Liquor item #$itemId settled: -\$$lineTotal debt.');
      return const Ok(null);
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  @override
  Future<Result<List<TableSessionEntity>>> getClosedSessions() async {
    try {
      final models = await _db.tableSessions.filter().statusEqualTo(TableStatus.closed).findAll();
      models.sort(
        (a, b) => (b.closedAt ?? b.openedAt).compareTo(a.closedAt ?? a.openedAt),
      );
      return Ok(models.map((m) => m.toEntity()).toList());
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  @override
  Future<Result<TableSessionEntity>> reactivateSession(int sessionId) async {
    try {
      final model = await _db.tableSessions.get(sessionId);
      if (model == null) {
        return Err(
          NotFoundFailure(
            message: 'Sesión de mesa #$sessionId no encontrada.',
          ),
        );
      }
      if (model.status != TableStatus.closed) {
        return const Err(
          BusinessRuleFailure(
            message: 'Solo se pueden reactivar mesas cerradas.',
          ),
        );
      }
      model
        ..status = TableStatus.open
        ..closedAt = null
        ..verificationCode = null;
      await IsarService.write((db) async {
        await db.tableSessions.put(model);
      });
      debugPrint('[OrderRepo] Session $sessionId reactivated.');
      return Ok(model.toEntity());
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  @override
  Future<Result<TableSessionEntity>> closeSession(int sessionId) async {
    try {
      final session = await _db.tableSessions.get(sessionId);
      if (session == null) {
        return Err(NotFoundFailure(message: 'Mesa #$sessionId no encontrada.'));
      }
      if (session.status == TableStatus.closed) {
        return Ok(session.toEntity());
      }

      final items = await _db.orderItems.filter().tableSessionIdEqualTo(sessionId).findAll();

      final activeItems = items.where((i) => i.status != OrderItemStatus.cancelled).toList();

      final payments =
          await _db.paymentReceipts.filter().tableSessionIdEqualTo(sessionId).findAll();

      final totalBill = activeItems.fold<int>(0, (s, i) => s + (i.price * i.quantity));
      final totalPaid = payments.fold<int>(0, (s, p) => s + (p.amountPaid - p.changeGiven));

      final isFullyCovered = activeItems.isNotEmpty && totalPaid >= totalBill && totalBill > 0;
      final allItemsPaid = activeItems.isNotEmpty && activeItems.every((i) => i.isPaid);

      if (activeItems.isEmpty || isFullyCovered || allItemsPaid || totalBill <= totalPaid) {
        final now = DateTime.now();
        for (final item in activeItems) {
          item.isPaid = true;
          if (item.status == OrderItemStatus.pending) {
            item.status = OrderItemStatus.delivered;
            item.deliveredAt = now;
          }
        }

        session.status = TableStatus.closed;
        session.closedAt = now;
        session.verificationCode ??=
            _generateVerificationCode('${session.id}:$totalBill:${now.millisecondsSinceEpoch}');

        await IsarService.write((db) async {
          if (activeItems.isNotEmpty) {
            await db.orderItems.putAll(activeItems);
          }
          await db.tableSessions.put(session);
        });

        debugPrint('[OrderRepo] Session $sessionId closed.');
        return Ok(session.toEntity());
      } else {
        final pending = totalBill - totalPaid;
        return Err(BusinessRuleFailure(
          message:
              'La mesa tiene un saldo pendiente de \$$pending. Debe liquidarse antes de cerrar.',
        ));
      }
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  static String _generateVerificationCode(String input) =>
      input.hashCode.toRadixString(36).toUpperCase().padLeft(6, '0').substring(0, 6);

  @override
  Future<Result<void>> deleteSession(int sessionId) async {
    try {
      final session = await _db.tableSessions.get(sessionId);
      if (session == null) return const Ok(null); // idempotent

      // Guard: any non-cancelled item blocks deletion.
      final activeItems = await _db.orderItems
          .filter()
          .tableSessionIdEqualTo(sessionId)
          .not()
          .statusEqualTo(OrderItemStatus.cancelled)
          .findAll();

      if (activeItems.isNotEmpty) {
        return const Err(
          BusinessRuleFailure(
            message: 'No se puede eliminar una mesa con ítems pendientes o pagados.',
          ),
        );
      }

      // Collect all item IDs (cancelled only at this point).
      final allItemIds =
          await _db.orderItems.filter().tableSessionIdEqualTo(sessionId).idProperty().findAll();

      await IsarService.write((db) async {
        if (allItemIds.isNotEmpty) {
          await db.orderItems.deleteAll(allItemIds);
        }
        await db.tableSessions.delete(sessionId);
      });

      debugPrint('[OrderRepo] Session $sessionId deleted.');
      return const Ok(null);
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  @override
  Future<Result<void>> deleteItem(int itemId) async {
    try {
      final model = await _db.orderItems.get(itemId);
      if (model == null) return const Ok(null); // idempotent

      if (model.status != OrderItemStatus.cancelled) {
        return const Err(
          BusinessRuleFailure(
            message: 'Solo se pueden eliminar ítems cancelados.',
          ),
        );
      }

      await IsarService.write((db) async {
        await db.orderItems.delete(itemId);
      });

      debugPrint('[OrderRepo] Cancelled item #$itemId deleted.');
      return const Ok(null);
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  @override
  Future<Result<void>> clearCancelledItems(int sessionId) async {
    try {
      final models = await _db.orderItems
          .filter()
          .tableSessionIdEqualTo(sessionId)
          .statusEqualTo(OrderItemStatus.cancelled)
          .findAll();

      if (models.isEmpty) return const Ok(null);

      final ids = models.map((m) => m.id).toList();
      await IsarService.write((db) async {
        await db.orderItems.deleteAll(ids);
      });

      debugPrint(
        '[OrderRepo] Cleared ${ids.length} cancelled item(s) from session $sessionId.',
      );
      return const Ok(null);
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  @override
  Future<Result<OrderItemEntity>> markDelivered(int itemId) async {
    try {
      final model = await _db.orderItems.get(itemId);
      if (model == null) {
        return Err(NotFoundFailure(message: 'Ítem #$itemId no encontrado.'));
      }

      // Idempotent: already delivered → return, no write.
      if (model.status == OrderItemStatus.delivered) {
        return Ok(model.toEntity());
      }

      // Only pending items can be delivered.
      if (model.status == OrderItemStatus.cancelled) {
        return const Err(
          BusinessRuleFailure(
            message: 'Un ítem cancelado no puede marcarse como entregado.',
          ),
        );
      }

      model
        ..status = OrderItemStatus.delivered
        ..deliveredAt = DateTime.now();

      await IsarService.write((db) async {
        await db.orderItems.put(model);
      });

      debugPrint('[OrderRepo] Item #$itemId marked delivered.');
      return Ok(model.toEntity());
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  @override
  Future<Result<void>> markItemsDelivered(List<int> itemIds) async {
    try {
      if (itemIds.isEmpty) return const Ok(null);
      final models = await _db.orderItems.getAll(itemIds);
      final now = DateTime.now();
      final toUpdate = <OrderItem>[];
      for (final m in models) {
        if (m != null && m.status == OrderItemStatus.pending) {
          m
            ..status = OrderItemStatus.delivered
            ..deliveredAt = now;
          toUpdate.add(m);
        }
      }
      if (toUpdate.isNotEmpty) {
        await IsarService.write((db) async {
          await db.orderItems.putAll(toUpdate);
        });
      }
      debugPrint(
        '[OrderRepo] ${toUpdate.length} item(s) marked delivered in batch.',
      );
      return const Ok(null);
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  @override
  Future<Result<void>> markTableDelivered(int sessionId) async {
    try {
      final pending = await _db.orderItems
          .filter()
          .tableSessionIdEqualTo(sessionId)
          .statusEqualTo(OrderItemStatus.pending)
          .findAll();
      if (pending.isEmpty) return const Ok(null);

      final now = DateTime.now();
      for (final m in pending) {
        m
          ..status = OrderItemStatus.delivered
          ..deliveredAt = now;
      }
      await IsarService.write((db) async {
        await db.orderItems.putAll(pending);
      });
      debugPrint('[OrderRepo] ${pending.length} items of table $sessionId delivered.');
      return const Ok(null);
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  @override
  Stream<List<OrderItemEntity>> watchTableItems(int sessionId) {
    return _db.orderItems.watchLazy(fireImmediately: true).asyncMap((_) async {
      final models = await _db.orderItems
          .filter()
          .tableSessionIdEqualTo(sessionId)
          .sortByOrderedAt()
          .findAll();
      return models.map((m) => m.toEntity()).toList();
    });
  }

  @override
  Stream<List<OrderItemEntity>> watchUnpaidLiquorItems() {
    return _db.orderItems.watchLazy(fireImmediately: true).asyncMap((_) async {
      final models = await _db.orderItems
          .filter()
          .categoryEqualTo(ProductCategory.liquor)
          .isPaidEqualTo(false)
          .not()
          .statusEqualTo(OrderItemStatus.cancelled)
          .sortByOrderedAt()
          .findAll();
      return models.map((m) => m.toEntity()).toList();
    });
  }

  // ── Radar operations ───────────────────────────────────────────────────────

  @override
  Stream<List<PendingRadarItem>> watchPendingRadarItems() {
    return _db.orderItems
        .watchLazy(fireImmediately: true)
        .asyncMap((_) => _assemblePendingRadarItems());
  }

  @override
  Future<Result<List<PendingRadarItem>>> getPendingRadarItems() async {
    try {
      final items = await _assemblePendingRadarItems();
      return Ok(items);
    } on IsarError catch (e, st) {
      return Err(DatabaseFailure(message: e.message, stackTrace: st));
    } catch (e, st) {
      return Err(DatabaseFailure(message: e.toString(), stackTrace: st));
    }
  }

  // ── Private helpers ────────────────────────────────────────────────────────

  Future<List<PendingRadarItem>> _assemblePendingRadarItems() async {
    // 1. Fetch all pending items across all tables.
    final pendingModels = await _db.orderItems
        .filter()
        .statusEqualTo(OrderItemStatus.pending)
        .sortByOrderedAt()
        .findAll();

    if (pendingModels.isEmpty) return [];

    // 2. Collect the unique session IDs referenced by those items.
    final sessionIds = pendingModels.map((m) => m.tableSessionId).toSet().toList();

    // 3. Batch-fetch all relevant sessions in one Isar call (no N+1).
    final sessionModels = await _db.tableSessions.getAll(sessionIds);

    // 4. Build a lookup map: sessionId → TableSession model.
    final sessionMap = <int, TableSession>{};
    for (final s in sessionModels) {
      if (s != null) sessionMap[s.id] = s;
    }

    // 5. Enrich each pending item with its table context.
    final result = <PendingRadarItem>[];
    for (final itemModel in pendingModels) {
      final session = sessionMap[itemModel.tableSessionId];
      if (session == null || !session.status.isActive) continue;
      result.add(
        PendingRadarItem(
          item: itemModel.toEntity(),
          tableNumber: session.tableNumber,
          tableApodo: session.apodo,
        ),
      );
    }

    return result;
  }
}

// ── Mapper extensions ──────────────────────────────────────────────────────────

extension _TableSessionMapper on TableSession {
  TableSessionEntity toEntity() => TableSessionEntity(
        id: id,
        tableNumber: tableNumber,
        apodo: apodo,
        status: status,
        openedAt: openedAt,
        closedAt: closedAt,
        verificationCode: verificationCode,
      );
}

// ── TableStatus extension (for isActive helper) ───────────────────────────────

extension _TableStatusX on TableStatus {
  bool get isActive => this == TableStatus.open || this == TableStatus.partiallyPaid;
}

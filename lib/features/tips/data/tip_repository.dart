import 'package:isar/isar.dart';

import '../../../core/database/isar_service.dart';
import '../../tables/data/models/table_session.dart';
import '../domain/tip_entity.dart';
import 'models/tip_entry.dart';

/// Las propinas solo se registran: nunca tocan las cuentas del monedero.
class TipRepository {
  const TipRepository();

  Isar get _db => IsarService.db;

  /// Propinas del turno, la más nueva primero.
  Stream<List<TipEntity>> watchTips() {
    return _db.tips.watchLazy(fireImmediately: true).asyncMap((_) async {
      final models = await _db.tips.where().sortByCreatedAtDesc().findAll();
      return models.map(_toEntity).toList();
    });
  }

  /// Guarda una propina. Con [tableSessionId] queda ligada a esa mesa.
  Future<void> addTip({required int amount, int? tableSessionId}) {
    if (amount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'La propina debe ser mayor a \$0.');
    }
    return IsarService.write((db) async {
      final session = tableSessionId == null ? null : await db.tableSessions.get(tableSessionId);
      await db.tips.put(
        TipEntry()
          ..amount = amount
          ..tableSessionId = session?.id
          ..tableNumber = session?.tableNumber
          ..createdAt = DateTime.now(),
      );
    });
  }

  Future<void> deleteTip(int id) => IsarService.write((db) => db.tips.delete(id));

  static TipEntity _toEntity(TipEntry m) => TipEntity(
        id: m.id,
        amount: m.amount,
        createdAt: m.createdAt,
        tableSessionId: m.tableSessionId,
        tableNumber: m.tableNumber,
      );
}

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../orders/presentation/providers/order_providers.dart';

/// Resumen de una mesa cerrada para la lista del historial.
class TableHistorySummary {
  const TableHistorySummary({required this.total, required this.itemCount});

  /// Total de la cuenta (sin ítems cancelados).
  final int total;

  /// Unidades consumidas (sin cancelados).
  final int itemCount;
}

/// Total y unidades de una mesa cerrada (`summaries` de `TableHistoryScreen`).
final tableHistorySummaryProvider = FutureProvider.family.autoDispose<TableHistorySummary, int>((
  ref,
  sessionId,
) async {
  final items = await ref.watch(tableOrderProvider(sessionId).future);
  final active = items.where((i) => !i.isCancelled);
  return TableHistorySummary(
    total: active.fold<int>(0, (s, i) => s + i.lineTotal),
    itemCount: active.fold<int>(0, (s, i) => s + i.quantity),
  );
});

import '../../orders/domain/entities/order_item_entity.dart';
import '../../orders/domain/entities/pending_radar_item.dart';
import 'entities/radar_bar_batch.dart';

/// Units picked per pending line: `{ orderItemId: units }`.
typedef RadarSelection = Map<int, int>;

/// Pure helpers of Pedidos (`domain/radar.ts` de la PWA): category grouping of the
/// bar view and the "Calcular" mode. Nothing here touches the database.

class RadarCategoryGroup {
  const RadarCategoryGroup({
    required this.category,
    required this.units,
    required this.batches,
  });

  final String category;

  /// Units pending across the category.
  final int units;
  final List<RadarBarBatch> batches;
}

/// Same naming the shift report uses, so a product lands in the same category everywhere.
String radarCategoryOf(RadarBarBatch batch) {
  final menu = batch.menuCategory?.trim();
  if (menu != null && menu.isNotEmpty) return menu;
  return batch.category == ProductCategory.liquor ? 'Licores' : 'Otros';
}

List<RadarCategoryGroup> groupBatchesByCategory(
  List<RadarBarBatch> batches,
  List<String> categoryOrder,
) {
  final order = <String, List<RadarBarBatch>>{};
  for (final batch in batches) {
    order.putIfAbsent(radarCategoryOf(batch), () => []).add(batch);
  }
  int sortIndex(String category) {
    final i = categoryOrder.indexOf(category);
    return i == -1 ? 9999 : i;
  }

  final groups = [
    for (final entry in order.entries)
      RadarCategoryGroup(
        category: entry.key,
        units: entry.value.fold(0, (sum, b) => sum + b.totalQuantity),
        batches: entry.value,
      ),
  ];
  // Dart's sort is not stable: break ties by first appearance to keep the order steady.
  final firstSeen = {for (var i = 0; i < groups.length; i++) groups[i].category: i};
  groups.sort((a, b) {
    final byOrder = sortIndex(a.category).compareTo(sortIndex(b.category));
    return byOrder != 0 ? byOrder : firstSeen[a.category]!.compareTo(firstSeen[b.category]!);
  });
  return groups;
}

int lineValue(PendingRadarItem ri, [int? units]) => ri.item.price * (units ?? ri.item.quantity);

int pendingValue(List<PendingRadarItem> items) => items.fold(0, (sum, ri) => sum + lineValue(ri));

class SelectionTable {
  const SelectionTable({
    required this.tableSessionId,
    required this.tableNumber,
    this.tableApodo,
    required this.units,
    required this.total,
  });

  final int tableSessionId;
  final int tableNumber;
  final String? tableApodo;
  final int units;
  final int total;
}

class SelectionSummary {
  const SelectionSummary({required this.units, required this.total, required this.byTable});

  final int units;
  final int total;
  final List<SelectionTable> byTable;
}

/// Lines delivered while the selection was open are ignored; units never exceed
/// what is pending.
SelectionSummary summarizeSelection(List<PendingRadarItem> items, RadarSelection selection) {
  final tables = <int, SelectionTable>{};
  var units = 0;
  var total = 0;
  for (final ri in items) {
    final requested = selection[ri.item.id] ?? 0;
    final picked = requested < ri.item.quantity ? requested : ri.item.quantity;
    if (picked <= 0) continue;
    final value = lineValue(ri, picked);
    units += picked;
    total += value;
    final previous = tables[ri.item.tableSessionId];
    tables[ri.item.tableSessionId] = SelectionTable(
      tableSessionId: ri.item.tableSessionId,
      tableNumber: ri.tableNumber,
      tableApodo: ri.tableApodo,
      units: (previous?.units ?? 0) + picked,
      total: (previous?.total ?? 0) + value,
    );
  }
  final byTable = tables.values.toList()..sort((a, b) => a.tableNumber.compareTo(b.tableNumber));
  return SelectionSummary(units: units, total: total, byTable: byTable);
}

/// Spreads [units] over lines in the given order (oldest first), never over a
/// line's quantity.
RadarSelection distributeUnits(List<({int id, int quantity})> lines, int units) {
  final result = <int, int>{};
  var left = units;
  for (final line in lines) {
    if (left <= 0) break;
    final take = left < line.quantity ? left : line.quantity;
    result[line.id] = take;
    left -= take;
  }
  return result;
}

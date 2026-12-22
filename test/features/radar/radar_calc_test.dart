import 'package:flutter_test/flutter_test.dart';
import 'package:the_base/features/orders/domain/entities/order_item_entity.dart';
import 'package:the_base/features/orders/domain/entities/pending_radar_item.dart';
import 'package:the_base/features/radar/domain/entities/radar_bar_batch.dart';
import 'package:the_base/features/radar/domain/radar_calc.dart';

PendingRadarItem _line(
  int id,
  int session,
  String name,
  int quantity, {
  int price = 10000,
  String? menuCategory,
  ProductCategory category = ProductCategory.standard,
  int minutesAgo = 0,
  int table = 1,
}) =>
    PendingRadarItem(
      item: OrderItemEntity(
        id: id,
        tableSessionId: session,
        productName: name,
        price: price,
        quantity: quantity,
        category: category,
        orderedAt: DateTime(2026, 1, 1, 20).subtract(Duration(minutes: minutesAgo)),
        status: OrderItemStatus.pending,
        isPaid: false,
        menuCategory: menuCategory,
      ),
      tableNumber: table,
    );

void main() {
  group('groupBatchesByCategory', () {
    test('uses the menu category, falls back to Licores / Otros and follows the menu order', () {
      final batches = [
        _line(1, 1, 'Aguila', 2, menuCategory: "Fría's"),
        _line(2, 1, 'Ron', 1, category: ProductCategory.liquor),
        _line(3, 1, 'Papas', 3),
        _line(4, 2, 'Poker', 1, menuCategory: "Fría's"),
      ].toBarBatches();

      final groups = groupBatchesByCategory(batches, ["Fría's", 'Otros', 'Licores']);

      expect(groups.map((g) => g.category), ["Fría's", 'Otros', 'Licores']);
      expect(groups.first.units, 3);
      expect(groups.first.batches.map((b) => b.productName), containsAll(['Aguila', 'Poker']));
    });

    test('unknown categories go last, in the order they first appear', () {
      final batches = [
        _line(1, 1, 'A', 1, menuCategory: 'Zeta', minutesAgo: 9),
        _line(2, 1, 'B', 1, menuCategory: 'Alfa', minutesAgo: 5),
        _line(3, 1, 'C', 1, menuCategory: 'Otros', minutesAgo: 1),
      ].toBarBatches();

      final groups = groupBatchesByCategory(batches, ['Otros']);

      expect(groups.map((g) => g.category), ['Otros', 'Zeta', 'Alfa']);
    });
  });

  group('summarizeSelection', () {
    test('sums picked units and splits them per table', () {
      final items = [
        _line(1, 10, 'Aguila', 2, table: 2),
        _line(2, 10, 'Poker', 1, price: 8000, table: 2),
        _line(3, 20, 'Aguila', 3, table: 1),
      ];

      final summary = summarizeSelection(items, {1: 2, 2: 1, 3: 1});

      expect(summary.units, 4);
      expect(summary.total, 2 * 10000 + 8000 + 10000);
      expect(summary.byTable.map((t) => t.tableNumber), [1, 2]);
      expect(summary.byTable.last.total, 28000);
    });

    test('never counts more than what is pending and ignores delivered lines', () {
      final items = [_line(1, 10, 'Aguila', 2)];

      final summary = summarizeSelection(items, {1: 9, 99: 4});

      expect(summary.units, 2);
      expect(summary.total, 20000);
    });
  });

  group('distributeUnits', () {
    test('fills the oldest lines first without exceeding each quantity', () {
      final result = distributeUnits([
        (id: 1, quantity: 2),
        (id: 2, quantity: 3),
        (id: 3, quantity: 1),
      ], 4);

      expect(result, {1: 2, 2: 2});
    });

    test('zero units picks nothing', () {
      expect(distributeUnits([(id: 1, quantity: 2)], 0), isEmpty);
    });
  });

  test('pendingValue adds price × quantity of every line', () {
    expect(pendingValue([_line(1, 1, 'A', 2), _line(2, 1, 'B', 1, price: 5000)]), 25000);
  });
}

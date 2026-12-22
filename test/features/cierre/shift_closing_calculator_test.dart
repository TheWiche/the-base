import 'package:flutter_test/flutter_test.dart';
import 'package:the_base/features/base_management/data/models/waiter_base_transaction.dart';
import 'package:the_base/features/base_management/domain/entities/base_transaction_entity.dart';
import 'package:the_base/features/billing/data/models/payment_receipt.dart';
import 'package:the_base/features/cierre/data/shift_closing_calculator.dart';
import 'package:the_base/features/cierre/domain/entities/shift_report.dart';
import 'package:the_base/features/orders/data/models/order_item.dart';
import 'package:the_base/features/orders/domain/entities/order_item_entity.dart';
import 'package:the_base/features/payments/domain/entities/payment_receipt_entity.dart';
import 'package:the_base/features/tables/data/models/table_session.dart';
import 'package:the_base/features/tables/domain/entities/table_session_entity.dart';
import 'package:the_base/features/tips/data/models/tip_entry.dart';

final _t0 = DateTime(2026, 5, 1, 18, 0);

WaiterBaseTransaction _tx(TransactionType type, int amount, {int minutes = 0}) =>
    WaiterBaseTransaction()
      ..type = type
      ..amount = amount
      ..timestamp = _t0.add(Duration(minutes: minutes));

TableSession _session(int id, int number,
        {String? apodo, TableStatus status = TableStatus.closed}) =>
    TableSession()
      ..id = id
      ..tableNumber = number
      ..apodo = apodo
      ..status = status
      ..openedAt = _t0.add(Duration(minutes: id))
      ..closedAt = status == TableStatus.closed ? _t0.add(Duration(minutes: id + 30)) : null;

OrderItem _item(
  int session,
  String name,
  int price,
  int qty, {
  ProductCategory category = ProductCategory.standard,
  OrderItemStatus status = OrderItemStatus.delivered,
  String? menuCategory,
  bool paid = true,
}) =>
    OrderItem()
      ..tableSessionId = session
      ..productName = name
      ..price = price
      ..quantity = qty
      ..category = category
      ..orderedAt = _t0
      ..status = status
      ..isPaid = paid
      ..menuCategory = menuCategory;

PaymentReceipt _receipt(
  int session,
  PaymentMethod method,
  int paid, {
  int change = 0,
  int tip = 0,
  bool legalized = true,
}) =>
    PaymentReceipt()
      ..tableSessionId = session
      ..amountPaid = paid
      ..changeGiven = change
      ..tipAmount = tip
      ..paymentMethod = method
      ..isLegalizedInCaja = legalized
      ..paidAt = _t0;

/// A tidy, fully closable shift: 2 tables, cash with change, a transfer with a
/// tip, one standalone transfer and one cancelled item.
ShiftData _closableShift() => ShiftData(
      transactions: [
        _tx(TransactionType.initial, 300000),
        _tx(TransactionType.increase, 100000, minutes: 60),
        _tx(TransactionType.liquorAdjustment, 80000, minutes: 70),
      ],
      sessions: [
        _session(1, 1, apodo: 'Terraza'),
        _session(2, 2),
      ],
      items: [
        _item(1, 'Aguila', 5000, 4, menuCategory: 'Cervezas'),
        _item(1, 'Michelada ', 12000, 1, menuCategory: 'Micheladas'),
        _item(2, 'Aguila', 5000, 2, menuCategory: 'Cervezas'),
        _item(2, 'Aguardiente', 80000, 1, category: ProductCategory.liquor, menuCategory: ' '),
        _item(2, 'Papas', 7000, 1, status: OrderItemStatus.cancelled),
        _item(99, 'Huérfano', 1000, 1), // session gone: must be ignored
      ],
      receipts: [
        _receipt(1, PaymentMethod.cash, 40000, change: 8000),
        _receipt(2, PaymentMethod.transfer, 90000, tip: 5000),
        _receipt(0, PaymentMethod.transfer, 25000),
      ],
    );

void main() {
  group('ShiftClosingCalculator.report', () {
    final data = _closableShift();
    final now = DateTime(2026, 5, 2, 2, 0);
    final report = ShiftClosingCalculator.report(data, now: now);

    test('adds sales per type, ignoring cancelled and orphan items', () {
      expect(report.grossSales, 4 * 5000 + 12000 + 2 * 5000 + 80000); // 122000
      expect(report.standardSales, 42000);
      expect(report.liquorSales, 80000);
      expect(report.unitsSold, 4 + 1 + 2 + 1);
      expect(report.cancelledCount, 1);
    });

    test('counts tables and rounds the average ticket', () {
      expect(report.tablesCount, 2);
      expect(report.avgTicket, 61000);
      expect(report.tables.map((t) => t.tableNumber), [1, 2]);
      expect(report.tables.first.inline, 'Terraza · M1');
      expect(report.tables.last.inline, 'Mesa 2');
    });

    test('splits how it was charged; standalone transfers do not count', () {
      expect(report.cashSales, 32000); // 40000 paid - 8000 change
      expect(report.transferSales, 90000);
      expect(report.tipsTotal, 5000);
      expect(report.standaloneTransfers, 25000);
      expect(report.tables.first.cash, 32000);
      expect(report.tables.last.transfer, 90000);
    });

    test('groups categories and products, biggest first', () {
      expect(report.categories.map((c) => c.name), ['Licores', 'Cervezas', 'Micheladas']);
      final cervezas = report.categories.firstWhere((c) => c.name == 'Cervezas');
      expect((cervezas.units, cervezas.total), (6, 30000));
      // Product names are trimmed so "Michelada " and "Michelada" would merge.
      expect(report.products.map((p) => p.name), ['Aguardiente', 'Aguila', 'Michelada']);
    });

    test('starts at the initial base and ends at "now"', () {
      expect(report.startedAt, _t0);
      expect(report.endedAt, now);
    });

    test('noted tips add to the tips total without touching the wallet', () {
      final base = _closableShift();
      final withTips = ShiftData(
        transactions: base.transactions,
        sessions: base.sessions,
        items: base.items,
        receipts: base.receipts,
        tips: [
          TipEntry()
            ..amount = 2000
            ..createdAt = _t0,
          TipEntry()
            ..amount = 5000
            ..tableSessionId = 1
            ..tableNumber = 1
            ..createdAt = _t0,
        ],
      );

      final tipped = ShiftClosingCalculator.report(withTips, now: now);
      expect(tipped.tipsTotal, report.tipsTotal + 7000);
      expect(tipped.grossSales, report.grossSales);
      expect(tipped.cashSales, report.cashSales);

      final before = ShiftClosingCalculator.walletSummary(base);
      final after = ShiftClosingCalculator.walletSummary(withTips);
      expect(after.expectedCashInHand, before.expectedCashInHand);
      expect(after.availableBalance, before.availableBalance);
      expect(after.totalDebt, before.totalDebt);
    });

    test('empty shift gives zeros and no average', () {
      final empty = ShiftClosingCalculator.report(
        const ShiftData(transactions: [], sessions: [], items: [], receipts: []),
        now: now,
      );
      expect(empty.grossSales, 0);
      expect(empty.avgTicket, 0);
      expect(empty.startedAt, isNull);
    });
  });

  group('ShiftClosingCalculator.walletSummary', () {
    test('uses the same rules as the live wallet', () {
      final s = ShiftClosingCalculator.walletSummary(_closableShift());
      expect(s.initialBase, 300000);
      expect(s.totalIncreases, 100000);
      expect(s.totalLiquorDebt, 80000);
      expect(s.cashPaymentsTotal, 32000);
      expect(s.verifiedTransfersTotal, 90000);
      expect(s.transferTipsTotal, 5000);
      expect(s.standaloneTransfersTotal, 25000);
      // Same as the live wallet: counts every delivered standard item, even the
      // orphan one (1.000) that the sales report ignores.
      expect(s.servedStandardItemsTotal, 43000);
      // Liquor item of table 2 is paid and table 2 has a verified payment.
      expect(s.verifiedLiquorPaymentsTotal, 80000);
      expect(s.totalDebt, 480000);
      expect(s.expectedCashInHand, 400000 + 32000 - 43000);
    });

    test('a transfer that is not legalized yet is not verified money', () {
      final data = ShiftData(
        transactions: [_tx(TransactionType.initial, 300000)],
        sessions: [_session(1, 1)],
        items: [_item(1, 'Aguila', 5000, 1)],
        receipts: [_receipt(1, PaymentMethod.transfer, 5000, legalized: false)],
      );
      expect(ShiftClosingCalculator.walletSummary(data).verifiedTransfersTotal, 0);
    });
  });

  group('ShiftClosingCalculator.prepare', () {
    test('builds the snapshot from stored data, with the report inside', () {
      final closing = ShiftClosingCalculator.prepare(_closableShift());
      final snap = closing.snapshot;
      expect(snap.initialBase, 300000);
      expect(snap.totalDebt, 480000);
      expect(snap.cashInHand, 389000);
      expect(snap.cashPaymentsTotal, 32000);
      expect(snap.verifiedTransfersTotal, 90000);

      final stored = ShiftReport.tryDecode(snap.reportJson);
      expect(stored, isNotNull);
      expect(stored!.grossSales, closing.report.grossSales);
      expect(stored.tables.length, 2);
      expect(stored.categories.first.name, 'Licores');
    });

    test('rejects a shift that was never started', () {
      expect(
        () => ShiftClosingCalculator.prepare(
          const ShiftData(transactions: [], sessions: [], items: [], receipts: []),
        ),
        throwsA(isA<ShiftClosingException>()
            .having((e) => e.message, 'message', 'No hay un turno activo para finalizar.')),
      );
    });

    test('a second closing finds the wiped shift and is rejected', () {
      // After finalizeShift the operational data is gone: same input as empty.
      expect(
        () => ShiftClosingCalculator.prepare(
          const ShiftData(transactions: [], sessions: [], items: [], receipts: []),
        ),
        throwsA(isA<ShiftClosingException>()),
      );
    });

    test('rejects open tables and names them', () {
      final base = _closableShift();
      final data = ShiftData(
        transactions: base.transactions,
        sessions: [
          ...base.sessions,
          _session(3, 7, status: TableStatus.open),
          _session(4, 5, status: TableStatus.partiallyPaid),
        ],
        items: base.items,
        receipts: base.receipts,
      );
      expect(
        () => ShiftClosingCalculator.prepare(data),
        throwsA(isA<ShiftClosingException>()
            .having((e) => e.message, 'message', 'Aún hay mesas abiertas: Mesa 5, Mesa 7.')),
      );
    });

    test('rejects pending radar items', () {
      final base = _closableShift();
      final data = ShiftData(
        transactions: base.transactions,
        sessions: base.sessions,
        items: [...base.items, _item(1, 'Aguila', 5000, 1, status: OrderItemStatus.pending)],
        receipts: base.receipts,
      );
      expect(
        () => ShiftClosingCalculator.prepare(data),
        throwsA(isA<ShiftClosingException>()
            .having((e) => e.message, 'message', contains('1 pedido pendiente'))),
      );
    });

    test('rejects transfers still waiting to be legalized', () {
      final base = _closableShift();
      final data = ShiftData(
        transactions: base.transactions,
        sessions: base.sessions,
        items: base.items,
        receipts: [
          ...base.receipts,
          _receipt(1, PaymentMethod.transfer, 10000, legalized: false),
        ],
      );
      expect(
        () => ShiftClosingCalculator.prepare(data),
        throwsA(isA<ShiftClosingException>()
            .having((e) => e.message, 'message', contains('1 transferencia sin legalizar'))),
      );
    });
  });

  group('ShiftReport JSON', () {
    test('survives a round trip', () {
      final report = ShiftClosingCalculator.report(_closableShift(), now: DateTime(2026, 5, 2));
      final back = ShiftReport.tryDecode(report.encode())!;
      expect(back.encode(), report.encode());
      expect(back.tables.first.apodo, 'Terraza');
    });

    test('old or broken snapshots decode to null instead of crashing', () {
      expect(ShiftReport.tryDecode(null), isNull);
      expect(ShiftReport.tryDecode(''), isNull);
      expect(ShiftReport.tryDecode('{not json'), isNull);
      expect(ShiftReport.tryDecode('[1,2]'), isNull);
    });
  });
}

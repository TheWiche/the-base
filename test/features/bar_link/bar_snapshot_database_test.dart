import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:the_base/core/database/isar_service.dart';
import 'package:the_base/core/errors/result.dart';
import 'package:the_base/features/bar_link/data/bar_snapshot_source.dart';
import 'package:the_base/features/bar_link/domain/bar_link.dart';
import 'package:the_base/features/bar_link/domain/bar_snapshot.dart';
import 'package:the_base/features/bar_link/domain/bar_tables.dart';
import 'package:the_base/features/billing/data/models/payment_receipt.dart';
import 'package:the_base/features/orders/data/models/order_item.dart';
import 'package:the_base/features/orders/data/repositories/order_repository_impl.dart';
import 'package:the_base/features/orders/domain/entities/order_item_entity.dart';
import 'package:the_base/features/payments/data/repositories/payment_repository_impl.dart';
import 'package:the_base/features/payments/domain/entities/payment_receipt_entity.dart';
import 'package:the_base/features/tables/data/models/table_session.dart';
import 'package:the_base/features/tables/domain/entities/table_session_entity.dart';

import '../../support/isar_test_db.dart';

T _ok<T>(Result<T> result) => switch (result) {
      Ok(:final value) => value,
      Err(:final failure) => fail(failure.message),
    };

/// The same cases as `barSnapshot.integration.test.ts` and `barTables.integration.test.ts` of
/// the PWA, on the real database.
void main() {
  final orders = OrderRepositoryImpl();
  final payments = PaymentRepositoryImpl();
  late int tableId;

  Future<List<WireLine>> lines() async => (await readBarSnapshot()).lines;
  Future<List<(String, int, String)>> seen() async =>
      [for (final l in await lines()) (l.product, l.quantity, l.state.name)];
  Future<OrderItemEntity> add({
    String product = 'Águila',
    int quantity = 4,
    bool? toBar = true,
  }) async =>
      _ok(
        await orders.addItem(
          AddItemParams(
            tableSessionId: tableId,
            productName: product,
            price: 5000,
            quantity: quantity,
            category: ProductCategory.standard,
            menuCategory: 'Cervezas',
            toBar: toBar,
          ),
        ),
      );
  Future<void> pay(OrderItemEntity item, int units) async => _ok(
        await payments.recordPayment(
          RecordPaymentParams(
            tableSessionId: tableId,
            selectedItemIds: [item.id],
            selectedQuantities: {item.id: units},
            amountPaid: units * item.price,
            billSubtotal: units * item.price,
            paymentMethod: PaymentMethod.cash,
          ),
        ),
      );
  Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 5));

  setUpAll(openTestDatabase);

  setUp(() async {
    await IsarService.clearAll();
    tableId = _ok(await orders.openTable(tableNumber: 3, apodo: 'Los cumpleañeros')).id;
  });

  test('sends the price but never the nickname, nor what the waiter did not choose to send',
      () async {
    await add();
    await add(product: 'Soda', toBar: null);
    final snapshot = await readBarSnapshot();
    expect(snapshot.lines, hasLength(1));
    expect(snapshot.lines.single.table, 3);
    final sent = jsonEncode([for (final l in snapshot.lines) l.toJson()]);
    expect(snapshot.lines.single.price, 5000);
    expect(sent, contains('"price":5000'));
    expect(sent, isNot(contains('cumple')));
    expect(jsonEncode([for (final t in snapshot.tables) t.toJson()]), isNot(contains('cumple')));
    expect(snapshot.keyByItemId, hasLength(1));
    // "Only note it": reaches the server as something not to prepare, which it ignores.
    await add(product: 'Mojito', toBar: false);
    expect((await seen())[1], ('Mojito', 4, 'cancelled'));
    expect(countUnsent(await lines(), snapshot.lines), 0);
  });

  test('a line can be withdrawn and sent later', () async {
    final item = await add();
    _ok(await orders.setItemToBar(item.id, false));
    expect(await seen(), [('Águila', 4, 'cancelled')]);
    _ok(await orders.setItemToBar(item.id, true));
    expect(await seen(), [('Águila', 4, 'pending')]);
    _ok(await orders.markDelivered(item.id));
    expect(await seen(), isEmpty);
    expect(await orders.setItemToBar(item.id, true), isA<Err<void>>());
  });

  test('still asks for every unit when part of the line is charged first', () async {
    final item = await add();
    final before = await lines();
    await pay(item, 1);
    final rows = await IsarService.db.orderItems.where().findAll();
    expect(rows, hasLength(2));
    expect(rows.map((r) => r.menuCategory), everyElement('Cervezas'));
    expect(await lines(), before);
  });

  test('keeps a drink charged in advance, even if that closes the table', () async {
    final item = await add();
    await pay(item, 4);
    final session = await IsarService.db.tableSessions.get(tableId);
    expect(session!.status, TableStatus.closed);
    expect(await seen(), [('Águila', 4, 'paid')]);
  });

  test('drops what was delivered before being charged', () async {
    final item = await add();
    await add(product: 'Soda');
    _ok(await orders.markDelivered(item.id));
    await tick();
    await pay(item, 4);
    expect(await seen(), [('Soda', 4, 'pending')]);
  });

  test('separates units added later when the choice is different', () async {
    final item = await add(quantity: 2);
    _ok(await orders.changeItemQuantity(item.id, 3, toBar: true));
    expect(await seen(), [('Águila', 3, 'pending')]);
    await tick();
    _ok(await orders.changeItemQuantity(item.id, 5, toBar: false)); // two forgotten ones
    expect(await seen(), [('Águila', 3, 'pending'), ('Águila', 2, 'cancelled')]);
    final rows = await IsarService.db.orderItems.where().findAll();
    expect(rows.fold(0, (sum, r) => sum + r.quantity), 5);
  });

  test('counts what the bar has not received', () async {
    final item = await add();
    final sent = await lines();
    expect(countUnsent(sent, []), 1);
    expect(countUnsent(sent, sent), 0);
    _ok(await orders.updateItemNote(item.id, 'sin hielo'));
    final edited = await lines();
    expect(countUnsent(edited, sent), 1);
    // Charging it is not something to tell the bar, unless the bar never saw the order.
    await pay(item, 4);
    final paid = await lines();
    expect(paid.single.state, BarLineState.paid);
    expect(countUnsent(paid, edited), 0);
    expect(countUnsent(paid, []), 1);
  });

  group('tables and payments', () {
    Future<void> receive({
      required int table,
      required int amount,
      int change = 0,
      TransferMethod? transfer,
    }) =>
        IsarService.write(
          (db) => db.paymentReceipts.put(
            PaymentReceipt()
              ..tableSessionId = table
              ..amountPaid = amount
              ..changeGiven = change
              ..tipAmount = 0
              ..paymentMethod = transfer == null ? PaymentMethod.cash : PaymentMethod.transfer
              ..transferMethodIndex = transfer?.index
              ..photoPath = '/fotos/comprobante.jpg'
              ..note = 'Don Pedro'
              ..isLegalizedInCaja = false
              ..paidAt = DateTime.now(),
          ),
        );

    test('says what each table ordered and paid, and nothing private', () async {
      await add(quantity: 2, toBar: null);
      await add(product: ' Águila', quantity: 1, toBar: false);
      final wrong = await add(product: 'Agua', quantity: 1);
      _ok(await orders.cancelItem(wrong.id));
      await receive(table: tableId, amount: 10000, change: 2000);
      await receive(table: tableId, amount: 4000, transfer: TransferMethod.nequi);
      await receive(table: 0, amount: 50000, transfer: TransferMethod.daviplata);

      final tables = (await readBarSnapshot()).tables;
      expect(tables, hasLength(2));
      final [first, loose] = [for (final t in tables) t.toJson()];
      expect(first, containsPair('table', 3));
      expect(first, containsPair('closedAt', null));
      expect(first['items'], [
        {'product': 'Águila', 'price': 5000, 'quantity': 3},
      ]);
      expect(
        [for (final p in tables.first.payments) (p.amount, p.method)],
        [(8000, 'cash'), (4000, 'nequi')],
      );
      // A transfer without a table travels as one with only that payment.
      expect(loose, containsPair('table', 0));
      expect(loose['closedAt'], loose['openedAt']);
      expect(loose['key'], isNegative);
      expect(tables.last.payments.single.method, 'daviplata');
      expect(jsonEncode([first, loose]), isNot(matches('cumple|Pedro|foto')));
    });

    test('loses no payment when the shift is closed without connection', () async {
      final item = await add(quantity: 2);
      Future<TableSync> read(TableSync sync) async =>
          sync.track((await readBarSnapshot()).tables, DateTime.now());

      var sync = await read(const TableSync());
      sync = sync.confirm(sync.next()!);
      expect(sync.next(), isNull);

      await pay(item, 2);
      sync = await read(sync);
      await IsarService.clearAll();
      sync = await read(sync);
      final late = sync.next()!;
      expect(late.gone, isEmpty);
      expect(late.tables.single.payments.single.amount, 10000);
      expect(late.tables.single.closedAt, isNotNull);

      // Then the bar is told that the phone does not have it any more, and nothing is left.
      sync = await read(sync.confirm(late));
      expect(sync.next()!.gone, [late.tables.single.ref]);
      sync = sync.confirm(sync.next()!);
      expect(jsonEncode(sync), jsonEncode(const TableSync()));
    });
  });

  test('repeating a round keeps the choice, and the stream follows every change', () async {
    final item = await add();
    final counts = <int>[];
    final sub = watchBarSnapshot().listen((s) => counts.add(s.lines.length));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await tick();
    _ok(await orders.repeatItems(tableId, [item.toAddItemParams(toBar: true)]));
    await Future<void>.delayed(const Duration(milliseconds: 200));
    _ok(await orders.cancelItem(item.id));
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await sub.cancel();
    expect(counts.first, 1);
    expect(counts.last, 2);
    expect((await seen()).map((l) => l.$3), ['cancelled', 'pending']);
  });
}

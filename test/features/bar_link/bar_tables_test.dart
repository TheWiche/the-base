import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:the_base/features/bar_link/domain/bar_tables.dart';

const _poker = TableItem(product: 'Poker', price: 6000, quantity: 1);

WireTable _table(int key, {int? closedAt, List<TableItem> items = const [_poker]}) =>
    WireTable(key: key, table: key, openedAt: 1000 + key, closedAt: closedAt, items: items);

void main() {
  final now = DateTime(2026, 5, 20, 23);

  test('sends each change once, and what changed while it was travelling again', () {
    var sync = const TableSync().track([_table(1)], now);
    final message = sync.next()!;
    expect(message.tables, hasLength(1));

    const water = TableItem(product: 'Agua', price: 3000, quantity: 1);
    final changed = _table(1, items: const [_poker, water]);
    sync = sync.track([changed], now).confirm(message);
    final again = sync.next()!;
    expect(again.tables.single.items.map((i) => i.product), ['Poker', 'Agua']);
    sync = sync.confirm(again);
    expect(sync.next(), isNull);
    // Opening the app again, with nothing new.
    sync = TableSync.parse(jsonDecode(jsonEncode(sync)));
    expect(sync.track([changed], now).next(), isNull);
    // With another name everything goes again.
    expect(sync.resend().track([changed], now).next()!.tables, hasLength(1));
  });

  test('what was not sent is still there after closing the app', () {
    final sync = const TableSync(sent: {'5/9': 'x'}).track([_table(1), _table(2)], now);
    final reopened = TableSync.parse(jsonDecode(jsonEncode(sync)));
    expect(jsonEncode(reopened), jsonEncode(sync));
    expect(reopened.next()!.tables, hasLength(2));
    expect(reopened.next()!.gone, ['5/9']);
    for (final broken in [
      null,
      'x',
      {'sent': 1},
      {
        'sent': {'1/1': 2},
        'unsent': [
          {'key': 1}
        ],
      },
    ]) {
      expect(TableSync.parse(broken).next(), isNull, reason: '$broken');
    }
  });

  test('splits a long night in several messages', () {
    var sync = const TableSync().track([for (var i = 1; i <= 95; i++) _table(i)], now);
    final sizes = <int>[];
    for (var m = sync.next(); m != null; m = sync.next()) {
      sizes.add(m.tables.length);
      sync = sync.confirm(m);
    }
    expect(sizes, [40, 40, 15]);

    final long = [
      for (var i = 0; i < 300; i++)
        TableItem(product: 'Producto $i ${'x' * 60}', price: 1000, quantity: 1),
    ];
    final heavy = const TableSync().track([_table(1, items: long), _table(2, items: long)], now);
    expect(heavy.next()!.tables, hasLength(1));
  });

  test('leaves alone the old tables that nobody changes', () {
    final old = _table(1, closedAt: now.subtract(const Duration(days: 2)).millisecondsSinceEpoch);
    final settled = TableSync(sent: {old.ref: 'x'});
    expect(settled.track([old], now).next(), isNull);
    // Opened again: it counts like any other.
    expect(settled.track([_table(1)], now).next(), isNotNull);
  });
}

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../orders/domain/entities/order_item_entity.dart';

/// The tables of this phone as the register sees them: what was ordered, what was paid and what
/// is owed (`barTables.ts` and `barTableSync.ts` de la PWA).
///
/// A table travels whole every time it changes, so losing the connection never leaves half an
/// account.

const _maxTablesPerMessage = 40;
const _maxGonePerMessage = 100;

/// The server refuses longer messages. Counted in characters, and an accent takes two bytes.
const _maxMessageLength = 60000;

/// Whoever does not close the shift for weeks keeps hundreds of tables that nobody changes.
const _settled = Duration(hours: 24);

/// Only what the register needs of each table and payment. What is private does not get this
/// far: the nickname, the photos, the notes and the name of whoever paid.
typedef BarSession = ({int id, int number, DateTime openedAt, DateTime? closedAt});
typedef BarPayment = ({int id, int sessionId, DateTime paidAt, int amount, String method});

final class TableItem {
  const TableItem({required this.product, required this.price, required this.quantity});

  static TableItem? tryParse(Object? raw) => switch (raw) {
        {
          'product': final String product,
          'price': final int price,
          'quantity': final int quantity,
        } =>
          TableItem(product: product, price: price, quantity: quantity),
        _ => null,
      };

  final String product;

  /// What the waiter charges for one unit.
  final int price;
  final int quantity;

  Map<String, Object?> toJson() => {'product': product, 'price': price, 'quantity': quantity};
}

final class TablePayment {
  const TablePayment({required this.at, required this.amount, required this.method});

  static TablePayment? tryParse(Object? raw) => switch (raw) {
        {'at': final int at, 'amount': final int amount, 'method': final String method} =>
          TablePayment(at: at, amount: amount, method: method),
        _ => null,
      };

  /// Milliseconds since epoch.
  final int at;
  final int amount;

  /// `cash`, `nequi`, `daviplata` or `other`.
  final String method;

  Map<String, Object?> toJson() => {'at': at, 'amount': amount, 'method': method};
}

/// What a phone sends of each table. The nickname never travels.
final class WireTable {
  const WireTable({
    required this.key,
    required this.table,
    required this.openedAt,
    this.closedAt,
    this.items = const [],
    this.payments = const [],
  });

  /// Null when [raw] is not a table saved by this app.
  static WireTable? tryParse(Object? raw) => switch (raw) {
        {
          'key': final int key,
          'table': final int table,
          'openedAt': final int openedAt,
          'closedAt': final int? closedAt,
          'items': final List<dynamic> items,
          'payments': final List<dynamic> payments,
        } =>
          WireTable(
            key: key,
            table: table,
            openedAt: openedAt,
            closedAt: closedAt,
            items: items.map(TableItem.tryParse).nonNulls.toList(),
            payments: payments.map(TablePayment.tryParse).nonNulls.toList(),
          ),
        _ => null,
      };

  final int key;

  /// 0: a transfer that does not belong to any table.
  final int table;

  /// Milliseconds since epoch.
  final int openedAt;
  final int? closedAt;
  final List<TableItem> items;
  final List<TablePayment> payments;

  /// Tells a table apart: row ids can be reused after erasing the data.
  String get ref => '$openedAt/$key';

  WireTable closeIfOpen(int time) => WireTable(
        key: key,
        table: table,
        openedAt: openedAt,
        closedAt: closedAt ?? time,
        items: items,
        payments: payments,
      );

  Map<String, Object?> toJson() => {
        'key': key,
        'table': table,
        'openedAt': openedAt,
        'closedAt': closedAt,
        'items': [for (final i in items) i.toJson()],
        'payments': [for (final p in payments) p.toJson()],
      };

  /// Changes when anything the register sees changes.
  String get fingerprint =>
      sha256.convert(utf8.encode(jsonEncode(toJson()))).toString().substring(0, 12);
}

/// What the register has to know about this phone's tables.
List<WireTable> buildBarTables({
  required Iterable<BarSession> sessions,
  required Iterable<OrderItemEntity> items,
  required Iterable<BarPayment> payments,
}) {
  final units = <int, Map<(String, int), int>>{};
  for (final item in items) {
    if (item.isCancelled) continue;
    // The same product twice is one line with more units.
    final table = units[item.tableSessionId] ??= {};
    final product = (item.productName.trim(), item.price);
    table[product] = (table[product] ?? 0) + item.quantity;
  }

  final known = {for (final s in sessions) s.id};
  final paid = <int, List<TablePayment>>{};
  final loose = <WireTable>[];
  for (final p in payments) {
    final at = p.paidAt.millisecondsSinceEpoch;
    final payment = TablePayment(at: at, amount: p.amount, method: p.method);
    if (known.contains(p.sessionId)) {
      (paid[p.sessionId] ??= []).add(payment);
    } else {
      // A transfer that does not belong to any table travels as one with only that payment.
      loose.add(WireTable(key: -p.id, table: 0, openedAt: at, closedAt: at, payments: [payment]));
    }
  }

  return [
    for (final s in sessions)
      WireTable(
        key: s.id,
        table: s.number,
        openedAt: s.openedAt.millisecondsSinceEpoch,
        closedAt: s.closedAt?.millisecondsSinceEpoch,
        items: [
          for (final MapEntry(key: (product, price), value: quantity)
              in (units[s.id] ?? const {}).entries)
            TableItem(product: product, price: price, quantity: quantity),
        ],
        payments: paid[s.id] ?? const [],
      ),
    ...loose,
  ];
}

/// One message of tables, until the bar confirms it.
final class TablesMessage {
  const TablesMessage({required this.tables, required this.gone});

  final List<WireTable> tables;
  final List<String> gone;

  Map<String, Object?> toJson() => {
        'tables': [for (final t in tables) t.toJson()],
        'gone': gone,
      };
}

/// What the bar has of this phone's tables, and what it is missing.
final class TableSync {
  const TableSync({this.sent = const {}, this.unsent = const {}, this.gone = const []});

  factory TableSync.parse(Object? raw) {
    if (raw case {'sent': final Map<dynamic, dynamic> sent, 'unsent': final List<dynamic> unsent}) {
      final gone = raw['gone'];
      return TableSync(
        sent: {
          for (final MapEntry(:key, :value) in sent.entries)
            if (value is String) '$key': value,
        },
        unsent: {
          for (final table in unsent.map(WireTable.tryParse).nonNulls) table.ref: table,
        },
        gone: gone is List ? gone.whereType<String>().toList() : const [],
      );
    }
    return const TableSync();
  }

  /// Fingerprint of each table the bar has, by [WireTable.ref].
  final Map<String, String> sent;

  /// Tables it has not confirmed. Saved: closing the shift erases them from the phone.
  final Map<String, WireTable> unsent;

  /// Tables the bar has and the phone does not any more.
  final List<String> gone;

  Map<String, Object?> toJson() => {
        'sent': sent,
        'unsent': [for (final t in unsent.values) t.toJson()],
        'gone': gone,
      };

  /// As if the bar had received nothing: with another name, everything has to be sent again.
  TableSync resend() => TableSync(unsent: unsent, gone: gone);

  /// Compares what the phone has now with what the bar has.
  TableSync track(List<WireTable> tables, DateTime now) {
    final time = now.millisecondsSinceEpoch;
    final here = <String>{};
    final missing = <String, WireTable>{};
    for (final table in tables) {
      final ref = table.ref;
      here.add(ref);
      final closedAt = table.closedAt;
      final isSettled = closedAt != null && closedAt < time - _settled.inMilliseconds;
      if (isSettled && sent.containsKey(ref)) continue;
      if (table.fingerprint != sent[ref]) missing[ref] = table;
    }
    for (final MapEntry(key: ref, value: table) in unsent.entries) {
      if (!here.contains(ref)) missing[ref] = table.closeIfOpen(time);
    }
    return TableSync(
      sent: sent,
      unsent: missing,
      gone: [
        for (final ref in sent.keys)
          if (!here.contains(ref) && !missing.containsKey(ref)) ref,
      ],
    );
  }

  /// What fits in one message; null when the bar already has everything.
  TablesMessage? next() {
    final tables = <WireTable>[];
    var length = 0;
    for (final table in unsent.values) {
      length += jsonEncode(table.toJson()).length;
      if (tables.isNotEmpty && length > _maxMessageLength) break;
      tables.add(table);
      if (tables.length == _maxTablesPerMessage) break;
    }
    if (tables.isEmpty && gone.isEmpty) return null;
    return TablesMessage(tables: tables, gone: gone.take(_maxGonePerMessage).toList());
  }

  /// The bar has that message. Its tables may have changed again in the meantime.
  TableSync confirm(TablesMessage message) {
    final has = {...sent};
    final missing = {...unsent};
    for (final table in message.tables) {
      final fingerprint = has[table.ref] = table.fingerprint;
      if (missing[table.ref]?.fingerprint == fingerprint) missing.remove(table.ref);
    }
    message.gone.forEach(has.remove);
    return TableSync(
      sent: has,
      unsent: missing,
      gone: [
        for (final ref in gone)
          if (!message.gone.contains(ref)) ref,
      ],
    );
  }
}

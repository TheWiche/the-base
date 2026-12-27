/// Link between the waiters' phones and the bar screen. Same protocol as the PWA:
/// the server and its rules live in the-base-pwa (`/server` and `src/domain/barLink.ts`).
///
/// Each phone always sends its COMPLETE list of lines, never single changes. Losing the
/// connection therefore cannot leave the bar half updated: the next list repairs everything.
library;

/// `--dart-define=BAR_SERVER_URL=...` overrides it for local tests.
const String kBarServerUrl = String.fromEnvironment(
  'BAR_SERVER_URL',
  defaultValue: 'https://the-base-barra.cotesyepez2.workers.dev',
);

/// The screen itself is a web page, the same one a TV or a laptop opens.
const String kBarScreenUrl = 'https://the-base-pwa.pages.dev/barra';

/// Where an invitation opens: `https://the-base-pwa.pages.dev/unirse#K7QM-4XPA`.
const String kInvitePath = '/unirse';

const String kBarCodeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
const int kBarCodeLength = 8;
const int kMaxWaiterName = 20;

/// WebSocket close code meaning "this code does not exist (any more)".
const int kCloseUnknownCode = 4404;

/// - `pending`: has to be prepared.
/// - `cancelled`: the waiter cancelled it.
/// - `paid`: charged before anybody delivered it. Charging marks products as delivered,
///   so without this a drink paid in advance would vanish from the bar unprepared.
enum BarLineState { pending, cancelled, paid }

/// What a phone sends. The nickname of the table and the payments never travel.
final class WireLine {
  const WireLine({
    required this.key,
    required this.table,
    required this.product,
    required this.quantity,
    required this.price,
    required this.note,
    required this.orderedAt,
    required this.state,
  });

  /// Null when [raw] is not a line saved by this app.
  static WireLine? tryParse(Object? raw) => switch (raw) {
        {
          'key': final int key,
          'table': final int table,
          'product': final String product,
          'quantity': final int quantity,
          'note': final String? note,
          'orderedAt': final int orderedAt,
          'state': final String state,
        } =>
          WireLine(
            key: key,
            table: table,
            product: product,
            quantity: quantity,
            // Absent on lines saved by v1.18.
            price: switch (raw) {
              {'price': final int price} => price,
              _ => null,
            },
            note: note,
            orderedAt: orderedAt,
            state: BarLineState.values.asNameMap()[state] ?? BarLineState.pending,
          ),
        _ => null,
      };

  final int key;
  final int table;
  final String product;
  final int quantity;

  /// What the waiter charges for one unit.
  final int? price;
  final String? note;

  /// Milliseconds since epoch.
  final int orderedAt;
  final BarLineState state;

  Map<String, Object?> toJson() => {
        'key': key,
        'table': table,
        'product': product,
        'quantity': quantity,
        if (price != null) 'price': price,
        'note': note,
        'orderedAt': orderedAt,
        'state': state.name,
      };

  @override
  bool operator ==(Object other) =>
      other is WireLine &&
      key == other.key &&
      table == other.table &&
      product == other.product &&
      quantity == other.quantity &&
      price == other.price &&
      note == other.note &&
      orderedAt == other.orderedAt &&
      state == other.state;

  @override
  int get hashCode => Object.hash(key, table, product, quantity, price, note, orderedAt, state);
}

/// What the server tells a phone. `seq` is the last list received on this connection.
final class BarStatus {
  const BarStatus({
    required this.seq,
    required this.ready,
    required this.screens,
    this.out = const [],
    this.soldOut = const [],
    this.calledAt,
  });

  static BarStatus? tryParse(Object? raw) {
    if (raw case {'t': 'status', 'seq': final int seq, 'ready': final List<dynamic> ready}) {
      final screens = raw['screens'];
      final out = raw['out'];
      final soldOut = raw['soldOut'];
      final calledAt = raw['calledAt'];
      return BarStatus(
        seq: seq,
        ready: ready.whereType<int>().toList(),
        screens: screens is int ? screens : 0,
        out: out is List ? out.whereType<int>().toList() : const [],
        soldOut: soldOut is List ? soldOut.whereType<String>().toList() : const [],
        calledAt: calledAt is int ? calledAt : null,
      );
    }
    return null;
  }

  final int seq;
  final List<int> ready;
  final int screens;
  final List<int> out;
  final List<String> soldOut;
  final int? calledAt;
}

/// "k7qm 4xpa" → "K7QM4XPA"; null when it cannot be a code.
String? parseBarCode(String raw) {
  final clean = raw.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  if (clean.length != kBarCodeLength) return null;
  return clean.split('').every(kBarCodeAlphabet.contains) ? clean : null;
}

/// Accepts the code alone, the link, or the whole message where the link came.
String? readBarInvite(String text) {
  final link = RegExp(
    r'/unirse[^\s#]*?(?:[?&]c=|#)([^\s&#]+)',
    caseSensitive: false,
  ).firstMatch(text);
  return parseBarCode(link?.group(1) ?? text);
}

String formatBarCode(String code) => '${code.substring(0, 4)}-${code.substring(4)}';

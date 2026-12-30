/// Link between the waiters' phones and the bar. Same protocol as the PWA:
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

/// Register, kitchens and administration are a web page, the same one a TV or a laptop opens.
/// It is their old address: it leads to [kAdminPath], and it also works on a device that still
/// has the page of an older version saved.
const String kBarScreenUrl = 'https://the-base-pwa.pages.dev/barra';
const String kAdminPath = '/admin';

/// Where an invitation opens: `https://the-base-pwa.pages.dev/unirse`, with the code of the bar
/// (`#K7QM-4XPA`) while the bar accepts it.
const String kInvitePath = '/unirse';

/// The protocol of the phones that ask to come in by name and send their tables.
const String kPhoneVersion = '2';

const String kBarCodeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
const int kBarCodeLength = 8;
const int kMaxWaiterName = 20;

/// WebSocket close code: this code does not exist (any more).
const int kCloseUnknownCode = 4404;

/// The register did not let this phone in, or took it out.
const int kCloseRefused = 4403;

/// - `pending`: has to be prepared.
/// - `cancelled`: the waiter cancelled it.
/// - `paid`: charged before anybody delivered it. Charging marks products as delivered,
///   so without this a drink paid in advance would vanish from the bar unprepared.
enum BarLineState { pending, cancelled, paid }

/// What a phone sends of each order. The nickname of the table never travels.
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
    this.waiting = false,
    this.tables,
    this.menu = 0,
  });

  static BarStatus? tryParse(Object? raw) {
    if (raw case {'t': 'status', 'seq': final int seq, 'ready': final List<dynamic> ready}) {
      final screens = raw['screens'];
      final out = raw['out'];
      final soldOut = raw['soldOut'];
      final calledAt = raw['calledAt'];
      final tables = raw['tables'];
      final menu = raw['menu'];
      return BarStatus(
        seq: seq,
        ready: ready.whereType<int>().toList(),
        screens: screens is int ? screens : 0,
        out: out is List ? out.whereType<int>().toList() : const [],
        soldOut: soldOut is List ? soldOut.whereType<String>().toList() : const [],
        calledAt: calledAt is int ? calledAt : null,
        waiting: raw['access'] == 'waiting',
        tables: tables is int ? tables : null,
        menu: menu is int ? menu : 0,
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

  /// Nobody at the bar has let this phone in yet.
  final bool waiting;

  /// The last message of tables received on this connection. Null on a server that does not
  /// take them.
  final int? tables;

  /// Version of the menu the bar has.
  final int menu;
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

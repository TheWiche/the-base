import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_base/core/theme/theme_provider.dart';
import 'package:the_base/features/bar_link/data/bar_socket.dart';
import 'package:the_base/features/bar_link/domain/bar_link.dart';
import 'package:the_base/features/bar_link/domain/bar_snapshot.dart';
import 'package:the_base/features/bar_link/domain/bar_tables.dart';
import 'package:the_base/features/bar_link/presentation/providers/bar_link_provider.dart';
import 'package:the_base/features/products/data/services/catalog_sync_service.dart';
import 'package:the_base/features/products/domain/catalog_sync.dart';

/// Este teléfono contra el servidor de verdad (repositorio the-base-pwa, carpeta `server`):
/// `npx wrangler dev test/worker.ts --port 8787` y luego
/// `flutter test --dart-define=BAR_SERVER_URL=http://localhost:8787 test/features/bar_link/bar_real_server_test.dart`
const _enabled = bool.hasEnvironment('BAR_SERVER_URL');
const _password = 'clave de prueba';

typedef _Json = Map<String, Object?>;

Future<Object?> _http(String method, String path, [_Json? body]) async {
  final client = HttpClient();
  try {
    final request = await client.openUrl(method, Uri.parse('$kBarServerUrl$path'));
    if (body != null) request.write(jsonEncode(body));
    final response = await request.close();
    return jsonDecode(await response.transform(utf8.decoder).join());
  } finally {
    client.close();
  }
}

Future<void> _until(bool Function() ready, String what) async {
  for (var i = 0; !ready(); i++) {
    if (i > 1000) fail('It never happened: $what');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// The register of the bar, message by message.
class _Register {
  late final WebSocket _ws;
  final _received = <_Json>[];
  final tables = <Object?, _Json>{};

  Future<void> open() async {
    final login = await _http('POST', '/bar/login', {'password': _password, 'role': 'register'});
    final token = (login! as _Json)['token']! as String;
    _ws = await WebSocket.connect(
      '${kBarServerUrl.replaceFirst('http', 'ws')}/bar/ws?v=2',
      protocols: ['the-base', token],
    );
    _ws.listen((data) {
      if (data == 'pong') return;
      final message = jsonDecode('$data') as _Json;
      _received.add(message);
      if (message['t'] == 'tables') {
        for (final t in (message['tables']! as List).cast<_Json>()) {
          tables[t['id']] = t;
        }
      }
    });
    await _until(() => _board != null, 'the board');
  }

  _Json? get _board => _received.where((m) => m['t'] == 'board').lastOrNull;
  _Json get _panel => _board!['panel']! as _Json;
  List<_Json> _list(Object? raw) => (raw as List? ?? const []).cast<_Json>();

  List<_Json> get requests => _list(_panel['requests']);
  _Json? waiter(String name) =>
      _list(_board!['waiters']).where((w) => w['name'] == name).firstOrNull;
  List<_Json> linesOf(String name) => _list(waiter(name)?['lines']);

  void send(_Json message) => _ws.add(jsonEncode(message));
  Future<void> close() => _ws.close();
}

void main() {
  late SharedPreferences prefs;
  late StreamController<BarSnapshot> db;
  late ProviderContainer container;
  late BarLinkNotifier link;
  BarLinkState state() => container.read(barLinkProvider);

  WireLine line(int key, String product) => WireLine(
        key: key,
        table: 4,
        product: product,
        quantity: 2,
        price: 9500,
        note: 'sin hielo',
        orderedAt: DateTime.now().millisecondsSinceEpoch,
        state: BarLineState.pending,
      );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = StreamController.broadcast();
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        barSnapshotSourceProvider.overrideWithValue(() => db.stream),
      ],
    );
    link = container.read(barLinkProvider.notifier)..start();
    await _http('GET', '/test/no-bar');
  });
  tearDown(() async {
    container.dispose();
    await db.close();
  });

  /// A bar like the ones from before the password, with its code.
  Future<String> oldBar() async {
    final time = DateTime.now().microsecondsSinceEpoch;
    final code = [
      for (var i = 0, n = time; i < kBarCodeLength; i++, n ~/= kBarCodeAlphabet.length)
        kBarCodeAlphabet[n % kBarCodeAlphabet.length],
    ].join();
    await _http('GET', '/test/room?code=$code');
    return code;
  }

  Future<_Register> openBar(String code) async {
    final made = await _http('POST', '/bar/password', {'password': _password, 'proof': code});
    expect(made, containsPair('ok', true));
    final register = _Register();
    await register.open();
    addTearDown(register.close);
    return register;
  }

  test(
    'comes in by name; orders, tables, payments and the menu get where they should',
    () async {
      expect(await link.link(null, 'Karla'), WaiterCheck.notReady);
      final register = await openBar(await oldBar());
      final notices = <BarNotice>[];
      link.notices.listen(notices.add);

      expect(await link.link(null, 'Karla'), WaiterCheck.ok);
      final opened = DateTime.now().millisecondsSinceEpoch - 60000;
      WireTable table({int paid = 0}) => WireTable(
            key: 1,
            table: 4,
            openedAt: opened,
            items: const [
              TableItem(product: 'Poker', price: 9500, quantity: 2),
              TableItem(product: 'Mojito', price: 9500, quantity: 2),
            ],
            payments: [if (paid > 0) TablePayment(at: opened, amount: paid, method: 'nequi')],
          );
      final orders = [line(11, 'Poker'), line(12, 'Mojito')];
      const keys = {11: 11, 12: 12};
      db.add(BarSnapshot(lines: orders, keyByItemId: keys, tables: [table()]));
      await _until(() => state().waiting && register.requests.isNotEmpty, 'the request');
      expect(register.requests.single['name'], 'Karla');
      expect(state().unsent, 2);
      expect(register.waiter('Karla'), isNull);

      final id = register.requests.single['id'];
      register.send({'t': 'admit', 'waiter': id, 'value': true});
      await _until(() => register.linesOf('Karla').length == 2, 'the order');
      await _until(() => state().unsent == 0 && !state().waiting, 'its confirmation');
      expect(notices.whereType<BarAcceptedNotice>(), hasLength(1));
      expect(register.linesOf('Karla').first, containsPair('price', 9500));
      expect(state().screens, 1);
      expect(await checkWaiter(null, 'another-phone', 'karla'), WaiterCheck.nameTaken);

      await _until(() => register.tables.isNotEmpty, 'the table');
      expect(register.tables.values.single, containsPair('waiter', 'Karla'));
      expect(register.tables.values.single, containsPair('table', 4));
      db.add(BarSnapshot(lines: orders, keyByItemId: keys, tables: [table(paid: 20000)]));
      await _until(
        () => (register.tables.values.single['payments']! as List).isNotEmpty,
        'the payment',
      );
      final payment = (register.tables.values.single['payments']! as List).single as _Json;
      expect(payment, containsPair('amount', 20000));
      expect(payment, containsPair('method', 'nequi'));

      void tap(String t, int key) => register.send({
            't': t,
            'waiter': id,
            'keys': [key],
            'value': true,
          });
      tap('ready', 11);
      await _until(() => state().readyItemIds.contains(11), 'ready');
      tap('out', 12);
      await _until(() => state().outItemIds.contains(12), 'out');
      register.send({'t': 'soldout', 'product': 'Mojito', 'value': true});
      await _until(() => state().soldOut.contains('Mojito'), 'sold out');
      register.send({'t': 'call', 'waiter': id, 'value': true});
      await _until(() => state().calledAt != null, 'the call');
      link.answerCall();
      await _until(() => register.waiter('Karla')!['calledAt'] == null, 'the answer');

      final version = state().menuVersion;
      Future<RemoteCatalogPayload> menu() async => parseRemoteCatalog(
            jsonDecode(await fetchCatalogText(Uri.parse(kCatalogUrl), const Duration(seconds: 5))),
          );
      final first = (await menu()).products.first;
      _Json product(int price) => {'name': first.name, 'price': price, 'category': first.category};
      register.send({'t': 'product', 'old': first.name, 'next': product(first.price + 500)});
      await _until(() => state().menuVersion == version + 1, 'the new menu');
      expect((await menu()).version, version + 1);
      expect((await menu()).products.first.price, first.price + 500);
      register.send({'t': 'product', 'old': first.name, 'next': null});
      await _until(() => state().menuVersion == version + 2, 'the menu without it');
      expect((await menu()).removed, [first.name]);

      // Reopening the app: it goes straight in and repeats nothing.
      final seen = register.tables.length;
      container.dispose();
      await _until(() => register.waiter('Karla')!['online'] == false, 'the phone gone');
      container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          barSnapshotSourceProvider.overrideWithValue(() => db.stream),
        ],
      );
      link = container.read(barLinkProvider.notifier)..start();
      db.add(BarSnapshot(lines: orders, keyByItemId: keys, tables: [table(paid: 20000)]));
      await _until(() => state().connection == BarConnection.online, 'the phone back');
      expect(state().waiting, isFalse);
      expect(state().unsent, 0);
      expect(register.tables, hasLength(seen));

      register.send({'t': 'admit', 'waiter': id, 'value': false});
      await _until(() => state().refused, 'being taken out');
      expect(state().isLinked, isFalse);
    },
    skip: _enabled ? false : 'Necesita BAR_SERVER_URL',
  );

  test(
    'a phone connected with the code stays in when the bar gets its password',
    () async {
      final code = await oldBar();
      expect(await checkWaiter('AAAAAAAA', 'another-phone', 'Camilo'), WaiterCheck.unknown);
      expect(await link.link(code, 'Camilo'), WaiterCheck.ok);
      db.add(BarSnapshot(lines: [line(11, 'Poker')], keyByItemId: const {11: 11}));
      await _until(() => state().unsent == 0, 'the order');

      final register = await openBar(code);
      expect(register.linesOf('Camilo'), hasLength(1));
      expect(register.waiter('Camilo'), containsPair('online', true));
      expect(state().waiting, isFalse);

      // The code stops working: whoever has it asks to come in like everybody else.
      register.send({'t': 'closeCode'});
      await _until(() => register._panel['code'] == null, 'the code closed');
      expect(await checkWaiter(code, 'another-phone', 'Karla'), WaiterCheck.unknown);
      expect(await link.link(code, 'Camilo R'), WaiterCheck.ok);
      await _until(() => state().connection == BarConnection.online, 'the phone back');
      expect(state().waiting, isFalse);
    },
    skip: _enabled ? false : 'Necesita BAR_SERVER_URL',
  );
}

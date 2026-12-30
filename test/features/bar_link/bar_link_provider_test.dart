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

const _code = 'K7QM4XPA';

WireLine _line(int key, String product) => WireLine(
      key: key,
      table: 1,
      product: product,
      quantity: 1,
      price: 5000,
      note: null,
      orderedAt: 1000 + key,
      state: BarLineState.pending,
    );

BarSnapshot _orders(List<WireLine> lines, {List<WireTable> tables = const []}) => BarSnapshot(
      lines: lines,
      keyByItemId: {for (final l in lines) l.key: l.key},
      tables: tables,
    );

WireTable _table(int key, {int paid = 0}) => WireTable(
      key: key,
      table: key,
      openedAt: 1000 + key,
      items: const [TableItem(product: 'Poker', price: 5000, quantity: 2)],
      payments: [if (paid > 0) TablePayment(at: 2000, amount: paid, method: 'cash')],
    );

/// A server the test controls message by message.
class _Server {
  late HttpServer _http;
  late int port;
  final uris = <Uri>[];
  final messages = <Map<String, Object?>>[];
  WebSocket? socket;

  Future<void> start([int port = 0]) async {
    _http = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    this.port = _http.port;
    _http.listen((request) async {
      uris.add(request.uri);
      final ws = socket = await WebSocketTransformer.upgrade(request);
      ws.listen((data) {
        if (data == 'ping') {
          ws.add('pong');
        } else {
          messages.add(jsonDecode('$data') as Map<String, Object?>);
        }
      });
    });
  }

  Future<void> stop() async {
    unawaited(socket?.close());
    await _http.close(force: true);
  }

  /// Without [tables] it is a server from before the phones sent them.
  void status(
    int seq, {
    List<int> ready = const [],
    List<int> out = const [],
    int? calledAt,
    bool waiting = false,
    int? tables,
    int menu = 8,
  }) =>
      socket!.add(
        jsonEncode({
          't': 'status',
          'seq': seq,
          'ready': ready,
          'screens': 1,
          'out': out,
          'soldOut': [if (out.isNotEmpty) 'Poker'],
          'calledAt': calledAt,
          'access': waiting ? 'waiting' : 'ok',
          if (tables != null) 'tables': tables,
          'menu': menu,
        }),
      );

  List<Map<String, Object?>> sent(String type) => [
        for (final m in messages)
          if (m['t'] == type) m,
      ];
}

Future<void> _until(bool Function() ready) async {
  for (var i = 0; !ready(); i++) {
    if (i > 500) fail('It never happened');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  late _Server server;
  late StreamController<BarSnapshot> db;
  late SharedPreferences prefs;
  late WaiterCheck answer;
  late bool codeWorks;
  final asked = <String?>[];

  ProviderContainer open() {
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        barServerUrlProvider.overrideWithValue('http://127.0.0.1:${server.port}'),
        barSnapshotSourceProvider.overrideWithValue(() => db.stream),
        waiterCheckerProvider.overrideWithValue((code, _, __) async {
          asked.add(code);
          return code != null && !codeWorks ? WaiterCheck.unknown : answer;
        }),
      ],
    );
    addTearDown(container.dispose);
    container.read(barLinkProvider.notifier).start();
    return container;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    server = _Server();
    await server.start();
    db = StreamController.broadcast();
    answer = WaiterCheck.ok;
    codeWorks = true;
    asked.clear();
  });
  tearDown(() async {
    await db.close();
    await server.stop();
  });

  test('without connecting the phone nothing touches the network', () async {
    final container = open();
    db.add(_orders([_line(1, 'Poker')]));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(server.uris, isEmpty);
    expect(container.read(barLinkProvider).isLinked, isFalse);
  });

  test('links, sends the orders and hears what the bar answers', () async {
    final container = open();
    final link = container.read(barLinkProvider.notifier);
    BarLinkState state() => container.read(barLinkProvider);
    final notices = <BarNotice>[];
    link.notices.listen(notices.add);

    expect(await link.link(_code, 'Camilo'), WaiterCheck.ok);
    await _until(() => server.uris.isNotEmpty);
    expect(server.uris.single.path, '/rooms/$_code/ws');
    expect(server.uris.single.queryParameters, containsPair('name', 'Camilo'));
    expect(server.uris.single.queryParameters, containsPair('role', 'waiter'));
    expect(server.uris.single.queryParameters, containsPair('v', '2'));

    // Nothing is sent before the database was read: an empty list means "all delivered".
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(server.messages, isEmpty);

    db.add(_orders([_line(1, 'Poker'), _line(2, 'Mojito')]));
    await _until(() => server.messages.isNotEmpty);
    expect(server.messages.single['t'], 'orders');
    expect(server.messages.single['lines'], hasLength(2));
    expect(state().unsent, 2);

    server.status(1);
    await _until(() => state().unsent == 0);
    expect(state().connection, BarConnection.online);
    expect(state().screens, 1);
    expect(notices, isEmpty);

    server.status(1, ready: [2]);
    await _until(() => notices.isNotEmpty);
    expect(state().readyItemIds, {2});
    expect(notices.single, isA<BarReadyNotice>());

    server.status(1, ready: [2], out: [1]);
    await _until(() => notices.length == 2);
    expect(state().outItemIds, {1});
    expect(state().soldOut, ['Poker']);
    expect((notices.last as BarOutNotice).products, ['Poker']);

    server.status(1, ready: [2], out: [1], calledAt: 5);
    await _until(() => state().calledAt == 5);
    expect(notices.last, isA<BarCallNotice>());
    link.answerCall();
    await _until(() => server.messages.last['t'] == 'here');
    expect(state().calledAt, isNull);
    // The answer crossed with a repeated call: it does not ring again.
    server.status(1, ready: [2], out: [1], calledAt: 5);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(state().calledAt, isNull);
    expect(notices, hasLength(3));

    link.unlink();
    await _until(() => server.messages.last['t'] == 'leave');
    expect(state().isLinked, isFalse);
    expect(link.savedName, 'Camilo');
  });

  test('says what the bar has not seen and sends it when the connection returns', () async {
    final container = open();
    await container.read(barLinkProvider.notifier).link(_code, 'Camilo');
    await _until(() => server.socket != null);
    final port = server.port;
    await server.stop();
    await _until(
      () => container.read(barLinkProvider).connection == BarConnection.offline,
    );
    db.add(_orders([_line(1, 'Poker')]));
    await _until(() => container.read(barLinkProvider).unsent == 1);

    await server.start(port);
    await _until(() => server.messages.isNotEmpty);
    server.status(server.messages.last['seq']! as int);
    await _until(() => container.read(barLinkProvider).unsent == 0);
  });

  test('reopening the app remembers the link, the ready ones and what was received', () async {
    final first = open();
    await first.read(barLinkProvider.notifier).link(_code, 'Camilo');
    db.add(_orders([_line(1, 'Poker')]));
    await _until(() => server.messages.isNotEmpty);
    server.status(1, ready: [1]);
    await _until(() => first.read(barLinkProvider).readyItemIds.isNotEmpty);
    first.dispose();
    await server.stop();

    final again = open();
    await Future<void>.delayed(Duration.zero);
    db.add(_orders([_line(1, 'Poker')]));
    await _until(() => again.read(barLinkProvider).readyItemIds.isNotEmpty);
    expect(again.read(barLinkProvider).config?.name, 'Camilo');
    expect(again.read(barLinkProvider).unsent, 0);
    await server.start();
  });

  test('without a code it waits for the register, and then sends what it had', () async {
    final container = open();
    final link = container.read(barLinkProvider.notifier);
    BarLinkState state() => container.read(barLinkProvider);
    final notices = <BarNotice>[];
    link.notices.listen(notices.add);

    expect(await link.link(null, 'Karla'), WaiterCheck.ok);
    db.add(_orders([_line(1, 'Poker')], tables: [_table(1)]));
    await _until(() => server.messages.isNotEmpty);
    expect(server.uris.single.path, '/bar/ws');
    server.status(0, waiting: true, tables: 0);
    await _until(() => state().waiting);
    expect(state().unsent, 1);
    expect(server.sent('tables'), isEmpty);

    // The register accepts: what it was not keeping goes again, and the tables with it.
    server.status(0, tables: 0);
    await _until(() => server.sent('orders').length == 2 && server.sent('tables').isNotEmpty);
    expect(state().waiting, isFalse);
    expect(notices.single, isA<BarAcceptedNotice>());
    server.status(2, tables: 1);
    await _until(() => state().unsent == 0);
    expect(state().menuVersion, 8);
  });

  test('sends each table once, with what was paid, and never to an old server', () async {
    final container = open();
    final link = container.read(barLinkProvider.notifier);
    await link.link(_code, 'Camilo');
    db.add(_orders([], tables: [_table(1), _table(2)]));
    await _until(() => server.messages.isNotEmpty);
    server.status(1);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(server.sent('tables'), isEmpty);

    // The server was updated: the phone connects again and says what it has.
    unawaited(server.socket!.close());
    await _until(() => server.uris.length == 2 && server.sent('orders').length == 2);
    server.status(2, tables: 0);
    await _until(() => server.sent('tables').isNotEmpty);
    final first = server.sent('tables').single;
    expect(first['tables'], hasLength(2));
    expect(first['gone'], isEmpty);
    // While that travels nothing else is sent, and nothing is sent twice.
    db.add(_orders([], tables: [_table(1, paid: 10000), _table(2)]));
    await Future<void>.delayed(const Duration(milliseconds: 200));
    server.status(2, tables: first['seq']! as int);
    await _until(() => server.sent('tables').length == 2);
    final [changed as Map<String, Object?>] = server.sent('tables').last['tables']! as List;
    expect(changed['key'], 1);
    expect(changed['payments'], [
      {'at': 2000, 'amount': 10000, 'method': 'cash'},
    ]);
    server.status(2, tables: server.sent('tables').last['seq']! as int);

    // Another name: the tables have to say who it is now.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await link.link(_code, 'Camilo R');
    db.add(_orders([], tables: [_table(1, paid: 10000), _table(2)]));
    await _until(() => server.uris.length == 3 && server.sent('orders').length == 3);
    server.status(3, tables: 0);
    await _until(() => server.sent('tables').length == 3);
    expect(server.sent('tables').last['tables'], hasLength(2));
  });

  test('the register takes the phone out: it stops and says so, also after reopening', () async {
    final container = open();
    await container.read(barLinkProvider.notifier).link(null, 'Camilo');
    await _until(() => server.socket != null);
    unawaited(server.socket!.close(kCloseRefused));
    await _until(() => container.read(barLinkProvider).refused);
    expect(container.read(barLinkProvider).isLinked, isFalse);
    final again = open();
    expect(again.read(barLinkProvider).refused, isTrue);
    expect(await again.read(barLinkProvider.notifier).link(null, 'Camilo'), WaiterCheck.ok);
    expect(again.read(barLinkProvider).refused, isFalse);
  });

  test('a code that no longer works asks to come in without it', () async {
    final container = open();
    codeWorks = false;
    final link = container.read(barLinkProvider.notifier);
    expect(await link.link(_code, 'Camilo'), WaiterCheck.ok);
    expect(asked, [_code, null]);
    expect(container.read(barLinkProvider).config?.code, isNull);
    await _until(() => server.uris.isNotEmpty);
    expect(server.uris.single.path, '/bar/ws');
  });

  test('a taken name does not link', () async {
    answer = WaiterCheck.nameTaken;
    final container = open();
    final result = await container.read(barLinkProvider.notifier).link(_code, 'Camilo');
    expect(result, WaiterCheck.nameTaken);
    expect(container.read(barLinkProvider).isLinked, isFalse);
    expect(server.uris, isEmpty);
  });
}

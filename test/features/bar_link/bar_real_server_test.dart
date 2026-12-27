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
import 'package:the_base/features/bar_link/presentation/providers/bar_link_provider.dart';

/// Este teléfono contra el servidor de verdad (repositorio the-base-pwa, carpeta `server`):
/// `npx wrangler dev --port 8787` y luego
/// `flutter test --dart-define=BAR_SERVER_URL=http://localhost:8787 test/features/bar_link/bar_real_server_test.dart`
const _enabled = bool.hasEnvironment('BAR_SERVER_URL');

Future<Map<String, Object?>> _http(String method, String path) async {
  final client = HttpClient();
  try {
    final request = await client.openUrl(method, Uri.parse('$kBarServerUrl$path'));
    final response = await request.close();
    return jsonDecode(await response.transform(utf8.decoder).join()) as Map<String, Object?>;
  } finally {
    client.close();
  }
}

Future<void> _until(bool Function() ready) async {
  for (var i = 0; !ready(); i++) {
    if (i > 1000) fail('It never happened');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  test(
    'order, ready, sold out, call and a new code',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final code = (await _http('POST', '/rooms'))['code']! as String;

      final board = <Map<String, Object?>>[];
      final screen = await WebSocket.connect(
        '${kBarServerUrl.replaceFirst('http', 'ws')}/rooms/$code/ws?role=screen',
      );
      screen.listen((data) {
        if (data != 'pong') board.add(jsonDecode('$data') as Map<String, Object?>);
      });
      List<Map<String, Object?>> waiters() =>
          ((board.lastWhere((m) => m['t'] == 'board', orElse: () => {})['waiters'] ?? <Object>[])
                  as List)
              .cast<Map<String, Object?>>();
      List<Map<String, Object?>> lines() => waiters().isEmpty
          ? const []
          : (waiters().single['lines']! as List).cast<Map<String, Object?>>();
      void tap(Map<String, Object?> message) =>
          screen.add(jsonEncode({'waiter': waiters().single['id'], ...message}));

      final db = StreamController<BarSnapshot>.broadcast();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          barSnapshotSourceProvider.overrideWithValue(() => db.stream),
        ],
      );
      final link = container.read(barLinkProvider.notifier)..start();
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

      expect(await checkWaiter('AAAAAAAA', 'x', 'Camilo'), WaiterCheck.unknown);
      expect(await link.link(code, 'Camilo'), WaiterCheck.ok);
      final orders = [line(11, 'Poker'), line(12, 'Mojito')];
      db.add(BarSnapshot(lines: orders, keyByItemId: {11: 11, 12: 12}));
      await _until(() => lines().length == 2 && state().unsent == 0);
      expect(waiters().single['name'], 'Camilo');
      expect(lines().first, containsPair('product', 'Poker'));
      expect(lines().first, containsPair('table', 4));
      expect(lines().first, containsPair('price', 9500));
      expect(state().screens, 1);
      expect(await checkWaiter(code, 'other phone', 'camilo'), WaiterCheck.nameTaken);

      tap({
        't': 'ready',
        'keys': [11],
        'value': true,
      });
      await _until(() => state().readyItemIds.contains(11));
      tap({
        't': 'out',
        'keys': [12],
        'value': true,
      });
      await _until(() => state().outItemIds.contains(12));
      screen.add(jsonEncode({'t': 'soldout', 'product': 'Mojito', 'value': true}));
      await _until(() => state().soldOut.contains('Mojito'));
      tap({'t': 'call', 'value': true});
      await _until(() => state().calledAt != null);
      link.answerCall();
      await _until(() => waiters().single['calledAt'] == null);

      await _http('DELETE', '/rooms/$code');
      await _until(() => state().codeRevoked);
      expect(state().isLinked, isFalse);

      container.dispose();
      await screen.close();
      await db.close();
    },
    skip: _enabled ? false : 'Necesita BAR_SERVER_URL',
  );
}

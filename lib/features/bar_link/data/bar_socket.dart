import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../domain/bar_link.dart';

enum BarConnection { connecting, online, offline }

const _pingEvery = Duration(seconds: 25);
const _pongTimeout = Duration(seconds: 8);
const _openTimeout = Duration(seconds: 10);

/// Short, because nothing here says that the network is back: the phone has to be connected again
/// before the waiter is told that the bar has not seen the order.
const _maxRetryMs = 5000;

/// The server does not want this phone: trying again would not help.
const _refused = [kCloseUnknownCode, kCloseRefused];

/// WebSocket that keeps itself connected. Phones lose the connection all the time (locked
/// screen, bad Wi-Fi) and often without any close event, so it is checked with ping/pong.
class BarSocket {
  BarSocket({
    required this.uri,
    required this.onOpen,
    required this.onMessage,
    required this.onConnection,
    required this.onRefused,
  }) {
    _pings = Timer.periodic(_pingEvery, (_) => _ping());
    // Not inside the constructor: the callbacks may need the finished object.
    scheduleMicrotask(_connect);
  }

  final Uri uri;
  final VoidCallback onOpen;
  final void Function(Object? message) onMessage;
  final void Function(BarConnection state) onConnection;
  final VoidCallback onRefused;

  WebSocket? _ws;
  late final Timer _pings;
  Timer? _retry;
  Timer? _pong;
  bool _stopped = false;
  bool _opening = false;
  int _failures = 0;

  /// Tells an attempt that finishes late that it was replaced.
  int _attempt = 0;

  bool get _isOpen => _ws?.readyState == WebSocket.open;

  /// False when there is no connection: nothing is queued, the caller sends its state on open.
  bool send(Map<String, Object?> message) {
    if (!_isOpen) return false;
    _ws!.add(jsonEncode(message));
    // A dead connection accepts messages silently: find out now, not at the next ping.
    _ping();
    return true;
  }

  /// The app came back to the front.
  void wake() {
    if (_stopped) return;
    if (_isOpen) {
      _ping();
    } else if (!_opening) {
      unawaited(_connect());
    }
  }

  void close() {
    _stopped = true;
    _pings.cancel();
    _retry?.cancel();
    _drop();
  }

  /// Leaves the current socket without waiting for its close event, which can take minutes.
  void _drop() {
    _attempt++;
    _opening = false;
    _pong?.cancel();
    _pong = null;
    final old = _ws;
    _ws = null;
    if (old != null) unawaited(old.close().then<void>((_) {}, onError: (_) {}));
  }

  void _retryLater() {
    _drop();
    if (_stopped) return;
    onConnection(BarConnection.offline);
    final base = min(_maxRetryMs, 1000 * pow(2, min(_failures, 10)).toInt());
    _failures++;
    _retry?.cancel();
    _retry = Timer(
      Duration(milliseconds: (base * (0.7 + Random().nextDouble() * 0.6)).round()),
      () => unawaited(_connect()),
    );
  }

  Future<void> _connect() async {
    _retry?.cancel();
    _drop();
    if (_stopped) return;
    if (_failures == 0) onConnection(BarConnection.connecting);
    final attempt = _attempt;
    _opening = true;

    final opening = WebSocket.connect(uri.toString());
    final WebSocket ws;
    try {
      ws = await opening.timeout(_openTimeout);
    } catch (_) {
      // If it opens after giving up, nobody will use it.
      unawaited(opening.then<void>((late) => late.close(), onError: (_) {}));
      if (attempt == _attempt) _retryLater();
      return;
    }
    if (attempt != _attempt) {
      unawaited(ws.close());
      return;
    }
    _opening = false;
    _ws = ws;
    ws.listen(
      (data) {
        if (identical(_ws, ws)) _receive(data);
      },
      onError: (_) {},
      onDone: () {
        if (!identical(_ws, ws)) return;
        if (_refused.contains(ws.closeCode)) {
          close();
          onRefused();
        } else {
          _retryLater();
        }
      },
    );
    onOpen();
  }

  void _receive(Object? data) {
    _pong?.cancel();
    _pong = null;
    if (data == 'pong') return;
    // A real message, not just the handshake: a refused phone also opens and then closes.
    _failures = 0;
    onConnection(BarConnection.online);
    try {
      onMessage(jsonDecode('$data'));
    } on FormatException catch (e) {
      debugPrint('[BarSocket] message ignored: $e');
    }
  }

  void _ping() {
    if (!_isOpen || _pong != null) return;
    _ws!.add('ping');
    _pong = Timer(_pongTimeout, _retryLater);
  }
}

/// The bar, or the way in with the code that was used before there was a password.
String barPath(String? code) => code == null ? '/bar' : '/rooms/$code';

/// - `unknown`: the code does not let anybody in.
/// - `notReady`: nobody has made the password of the bar yet.
enum WaiterCheck { ok, unknown, unreachable, nameTaken, notReady }

/// Can this phone come in with this name? Without [code] it asks for the only bar there is.
Future<WaiterCheck> checkWaiter(String? code, String deviceId, String name) async {
  final client = HttpClient()..connectionTimeout = _openTimeout;
  try {
    final uri = Uri.parse('$kBarServerUrl${barPath(code)}')
        .replace(queryParameters: {'id': deviceId, 'name': name});
    final request = await client.getUrl(uri).timeout(_openTimeout);
    final response = await request.close().timeout(_openTimeout);
    final body = jsonDecode(await response.transform(utf8.decoder).join().timeout(_openTimeout));
    // Only what our own server writes. A page of the Wi-Fi asking to log in is no answer.
    return switch (body) {
      {'ok': true, 'ready': false} => WaiterCheck.notReady,
      {'ok': true, 'nameTaken': true} => WaiterCheck.nameTaken,
      {'ok': true} => WaiterCheck.ok,
      {'error': 'unknown_code'} => WaiterCheck.unknown,
      _ => WaiterCheck.unreachable,
    };
  } catch (_) {
    return WaiterCheck.unreachable;
  } finally {
    client.close(force: true);
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/theme_provider.dart';
import '../../data/bar_snapshot_source.dart';
import '../../data/bar_socket.dart';
import '../../domain/bar_link.dart';
import '../../domain/bar_snapshot.dart';
import '../../domain/bar_tables.dart';

/// The waiter's side of the bar. Optional: without connecting the phone nothing here touches
/// the network and the app stays exactly as offline as it always was.

const _configKey = 'the_base_bar_link';
const _readyKey = 'the_base_bar_ready';
const _outKey = 'the_base_bar_out';
const _soldOutKey = 'the_base_bar_sold_out';
const _receivedKey = 'the_base_bar_received';
const _waiterKey = 'the_base_bar_waiter';
const _refusedKey = 'the_base_bar_revoked';
const _tablesKey = 'the_base_bar_tables';
const _sendDelay = Duration(milliseconds: 150);

/// Nobody is waiting for the accounts: several changes in a row travel together.
const _tablesDelay = Duration(seconds: 3);

final class BarLinkConfig {
  const BarLinkConfig({required this.code, required this.name, required this.deviceId});

  static BarLinkConfig? tryParse(Object? raw) => switch (raw) {
        {
          'code': final String? code,
          'name': final String name,
          'deviceId': final String deviceId,
        } =>
          BarLinkConfig(code: code, name: name, deviceId: deviceId),
        _ => null,
      };

  /// On the phones that came in with a code, from before the bar had a password.
  final String? code;
  final String name;
  final String deviceId;

  Map<String, Object?> toJson() => {'code': code, 'name': name, 'deviceId': deviceId};
}

@immutable
final class BarLinkState {
  const BarLinkState({
    this.config,
    this.connection = BarConnection.connecting,
    this.waiting = false,
    this.screens = 0,
    this.unsent = 0,
    this.readyItemIds = const {},
    this.outItemIds = const {},
    this.soldOut = const [],
    this.calledAt,
    this.menuVersion = 0,
    this.refused = false,
  });

  final BarLinkConfig? config;
  final BarConnection connection;

  /// Nobody at the bar has let this phone in yet.
  final bool waiting;

  /// Bar screens currently on.
  final int screens;

  /// Order changes the bar has not received.
  final int unsent;

  /// Pending order items the bar already prepared.
  final Set<int> readyItemIds;

  /// Pending order items the bar cannot prepare.
  final Set<int> outItemIds;

  /// Products nobody should order now.
  final List<String> soldOut;

  /// The bar is calling this waiter.
  final int? calledAt;

  /// Version of the menu the bar has.
  final int menuVersion;

  /// The bar did not let this phone in, or took it out.
  final bool refused;

  bool get isLinked => config != null;

  BarLinkState copyWith({
    BarConnection? connection,
    bool? waiting,
    int? screens,
    int? unsent,
    Set<int>? readyItemIds,
    Set<int>? outItemIds,
    List<String>? soldOut,
    int? Function()? calledAt,
    int? menuVersion,
    bool? refused,
  }) =>
      BarLinkState(
        config: config,
        connection: connection ?? this.connection,
        waiting: waiting ?? this.waiting,
        screens: screens ?? this.screens,
        unsent: unsent ?? this.unsent,
        readyItemIds: readyItemIds ?? this.readyItemIds,
        outItemIds: outItemIds ?? this.outItemIds,
        soldOut: soldOut ?? this.soldOut,
        calledAt: calledAt == null ? this.calledAt : calledAt(),
        menuVersion: menuVersion ?? this.menuVersion,
        refused: refused ?? this.refused,
      );
}

/// The bar has something new to say to this waiter.
sealed class BarNotice {
  const BarNotice();
}

final class BarReadyNotice extends BarNotice {
  const BarReadyNotice();
}

final class BarOutNotice extends BarNotice {
  const BarOutNotice(this.products);

  /// What the bar ran out of.
  final List<String> products;
}

final class BarCallNotice extends BarNotice {
  const BarCallNotice();
}

final class BarAcceptedNotice extends BarNotice {
  const BarAcceptedNotice();
}

final barSnapshotSourceProvider =
    Provider<Stream<BarSnapshot> Function()>((ref) => watchBarSnapshot);

typedef WaiterChecker = Future<WaiterCheck> Function(String? code, String deviceId, String name);
final waiterCheckerProvider = Provider<WaiterChecker>((ref) => checkWaiter);

/// Only tests change it.
final barServerUrlProvider = Provider<String>((ref) => kBarServerUrl);

final barLinkProvider = NotifierProvider<BarLinkNotifier, BarLinkState>(BarLinkNotifier.new);

class BarLinkNotifier extends Notifier<BarLinkState> {
  Set<int> _ready = {};
  Set<int> _out = {};

  /// Answered here, maybe before the server knows it.
  int? _answeredCall;
  BarSnapshot? _snapshot;

  /// Saved, so reopening the app without internet does not claim the bar missed old orders.
  List<WireLine> _received = [];
  final _sent = <int, List<WireLine>>{};
  int _seq = 0;
  BarSocket? _socket;
  StreamSubscription<BarSnapshot>? _query;
  Timer? _sendTimer;

  TableSync _tables = const TableSync();
  int _tablesSeq = 0;

  /// The message the bar has not confirmed. One at a time, so nothing travels twice.
  TablesMessage? _tablesOnTheWay;

  /// False until the bar lets this phone in, and always with a server that has not updated.
  bool _barTakesTables = false;
  Timer? _tablesTimer;
  bool _running = false;
  final _notices = StreamController<BarNotice>.broadcast();

  Stream<BarNotice> get notices => _notices.stream;

  @override
  BarLinkState build() {
    ref.onDispose(() {
      _running = false;
      _disconnect();
      unawaited(_notices.close());
    });
    _ready = _loadList<int>(_readyKey).toSet();
    _out = _loadList<int>(_outKey).toSet();
    _received = _loadList<Object>(_receivedKey).map(WireLine.tryParse).nonNulls.toList();
    _tables = TableSync.parse(_load(_tablesKey));
    return BarLinkState(
      config: BarLinkConfig.tryParse(_load(_configKey)),
      soldOut: _loadList<String>(_soldOutKey),
      refused: _load(_refusedKey) == true,
    );
  }

  /// Keeps the orders on the bar screen from now on, on any page of the app.
  void start() {
    if (_running) return;
    _running = true;
    _connect();
  }

  /// The app came back to the front: check the connection now.
  void wake() => _socket?.wake();

  String get savedName => _savedWaiter?.name ?? '';

  /// Connects the phone, or changes the waiter's name when it is already connected. The code
  /// only saves the wait: with it, nobody has to accept the phone.
  Future<WaiterCheck> link(String? code, String name) async {
    final deviceId = _savedWaiter?.deviceId ?? _newDeviceId();
    final result = await ref.read(waiterCheckerProvider)(code, deviceId, name);
    // The bar turned the code off: it asks to come in, like the ones that have none.
    if (result == WaiterCheck.unknown && code != null) return link(null, name);
    if (result != WaiterCheck.ok) return result;
    if (state.isLinked && state.config?.code != code) {
      // Another way in: the bar must not keep waiting for the old one.
      unlink();
    } else {
      _disconnect();
    }
    // Its tables were sent with the other name.
    if (state.config?.name != name) _saveTables(_tables.resend());
    final config = BarLinkConfig(code: code, name: name, deviceId: deviceId);
    _save(_waiterKey, {'name': name, 'deviceId': deviceId});
    _save(_configKey, config.toJson());
    _save(_refusedKey, null);
    state = BarLinkState(config: config, soldOut: state.soldOut, calledAt: state.calledAt);
    _connect();
    return WaiterCheck.ok;
  }

  void unlink() {
    _socket?.send({'t': 'leave'});
    _forget();
  }

  void answerCall() {
    _answeredCall = state.calledAt;
    state = state.copyWith(calledAt: () => null);
    // Without connection it is sent again when the server repeats the call.
    _socket?.send({'t': 'here'});
  }

  void dismissRefused() => _setRefused(false);

  // ── Connection ─────────────────────────────────────────────────────────────

  void _connect() {
    final config = state.config;
    if (!_running || config == null) return;
    _query = ref.read(barSnapshotSourceProvider)().listen(
      (value) {
        _saveTables(_tables.track(value.tables, DateTime.now()));
        if (_tables.next() != null) _tablesTimer ??= Timer(_tablesDelay, _sendTables);
        final changed = _snapshot == null || !listEquals(value.lines, _snapshot!.lines);
        _snapshot = value;
        _refresh();
        if (!changed) return;
        _sendTimer?.cancel();
        _sendTimer = Timer(_sendDelay, _sendOrders);
      },
      onError: (Object e) => debugPrint('[BarLink] orders could not be read: $e'),
    );
    final server = Uri.parse(ref.read(barServerUrlProvider));
    _socket = BarSocket(
      uri: server.replace(
        scheme: server.scheme == 'http' ? 'ws' : 'wss',
        path: '${barPath(config.code)}/ws',
        queryParameters: {
          'role': 'waiter',
          'id': config.deviceId,
          'name': config.name,
          'v': kPhoneVersion,
        },
      ),
      onOpen: () {
        _sent.clear();
        _tablesOnTheWay = null;
        _barTakesTables = false;
        _sendOrders();
      },
      onMessage: (message) {
        final status = BarStatus.tryParse(message);
        if (status != null) _onStatus(status);
      },
      onConnection: (connection) {
        if (connection != state.connection) state = state.copyWith(connection: connection);
      },
      onRefused: () {
        _forget();
        _setRefused(true);
      },
    );
  }

  void _disconnect() {
    _sendTimer?.cancel();
    _tablesTimer?.cancel();
    _tablesTimer = null;
    _tablesOnTheWay = null;
    _barTakesTables = false;
    unawaited(_query?.cancel());
    _socket?.close();
    _query = null;
    _socket = null;
    _snapshot = null;
    _sent.clear();
  }

  void _forget() {
    _disconnect();
    _ready = {};
    _out = {};
    _received = [];
    _tables = const TableSync();
    for (final key in [_configKey, _readyKey, _outKey, _soldOutKey, _receivedKey, _tablesKey]) {
      _save(key, null);
    }
    state = BarLinkState(refused: state.refused);
  }

  void _sendOrders() {
    _sendTimer?.cancel();
    final snapshot = _snapshot;
    // Never send before reading the database: an empty list means "everything was delivered".
    if (snapshot == null) return;
    final sent = _socket?.send({
      't': 'orders',
      'seq': _seq + 1,
      'now': DateTime.now().millisecondsSinceEpoch,
      'lines': [for (final l in snapshot.lines) l.toJson()],
    });
    if (sent ?? false) _sent[++_seq] = snapshot.lines;
  }

  void _saveTables(TableSync next) {
    _tables = next;
    _save(_tablesKey, next.toJson());
  }

  void _sendTables() {
    _tablesTimer?.cancel();
    _tablesTimer = null;
    if (!_barTakesTables || _tablesOnTheWay != null) return;
    final message = _tables.next();
    if (message == null) return;
    final sent = _socket?.send({
      't': 'tables',
      'seq': _tablesSeq + 1,
      'now': DateTime.now().millisecondsSinceEpoch,
      ...message.toJson(),
    });
    if (sent ?? false) {
      _tablesSeq++;
      _tablesOnTheWay = message;
    }
  }

  void _onTablesReceived(int seq) {
    final message = _tablesOnTheWay;
    if (message != null && seq >= _tablesSeq) {
      _saveTables(_tables.confirm(message));
      _tablesOnTheWay = null;
    }
    // Otherwise the change that just happened goes when its time comes.
    if (_tablesTimer == null) _sendTables();
  }

  void _onStatus(BarStatus msg) {
    final accepted = state.waiting && !msg.waiting;
    final lines = _sent[msg.seq];
    if (lines != null && !identical(lines, _received)) {
      _received = lines;
      _save(_receivedKey, [for (final l in lines) l.toJson()]);
    }
    _sent.removeWhere((seq, _) => seq < msg.seq);

    final newReady = msg.ready.any((key) => !_ready.contains(key));
    final newOut = msg.out.where((key) => !_out.contains(key)).toSet();
    _ready = msg.ready.toSet();
    _out = msg.out.toSet();
    _save(_readyKey, msg.ready);
    _save(_outKey, msg.out);
    _save(_soldOutKey, msg.soldOut);

    final answered = msg.calledAt != null && msg.calledAt == _answeredCall;
    if (answered) _socket?.send({'t': 'here'});
    final call = answered ? null : msg.calledAt;
    final newCall = call != null && call != state.calledAt;
    state = state.copyWith(
      screens: msg.screens,
      soldOut: msg.soldOut,
      calledAt: () => call,
      waiting: msg.waiting,
      menuVersion: msg.menu,
    );
    _refresh();
    // What was sent while waiting was not kept.
    if (accepted) _sendOrders();
    final tables = msg.tables;
    _barTakesTables = tables != null && !msg.waiting;
    if (tables != null && !msg.waiting) _onTablesReceived(tables);

    if (accepted) _notices.add(const BarAcceptedNotice());
    if (newReady) _notices.add(const BarReadyNotice());
    if (newOut.isNotEmpty) {
      final names = {
        for (final l in _received)
          if (newOut.contains(l.key)) l.product,
      };
      _notices.add(BarOutNotice(names.toList()));
    }
    if (newCall) _notices.add(const BarCallNotice());
  }

  void _refresh() {
    final ready = <int>{};
    final out = <int>{};
    _snapshot?.keyByItemId.forEach((itemId, key) {
      if (_ready.contains(key)) ready.add(itemId);
      if (_out.contains(key)) out.add(itemId);
    });
    state = state.copyWith(
      readyItemIds: ready,
      outItemIds: out,
      unsent: countUnsent(_snapshot?.lines ?? const [], _received),
    );
  }

  /// Saved, because the phone may be reopened later: it must not stop sending without saying so.
  void _setRefused(bool refused) {
    _save(_refusedKey, refused ? true : null);
    state = state.copyWith(refused: refused);
  }

  // ── Storage ────────────────────────────────────────────────────────────────

  /// Kept after disconnecting: the same phone keeps its name and is not taken for somebody else.
  ({String name, String deviceId})? get _savedWaiter => switch (_load(_waiterKey)) {
        {'name': final String name, 'deviceId': final String id} => (name: name, deviceId: id),
        _ => null,
      };

  Object? _load(String key) {
    final raw = ref.read(sharedPreferencesProvider).getString(key);
    if (raw == null) return null;
    try {
      return jsonDecode(raw);
    } on FormatException {
      return null;
    }
  }

  List<T> _loadList<T>(String key) => switch (_load(key)) {
        final List<dynamic> list => list.whereType<T>().toList(),
        _ => [],
      };

  void _save(String key, Object? value) {
    final prefs = ref.read(sharedPreferencesProvider);
    unawaited(value == null ? prefs.remove(key) : prefs.setString(key, jsonEncode(value)));
  }
}

/// Random UUID (v4): tells this phone apart from another waiter with the same name.
String _newDeviceId() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return [
    hex.substring(0, 8),
    hex.substring(8, 12),
    hex.substring(12, 16),
    hex.substring(16, 20),
    hex.substring(20),
  ].join('-');
}

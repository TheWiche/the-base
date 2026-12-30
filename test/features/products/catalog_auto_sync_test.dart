import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_base/core/theme/theme_provider.dart';
import 'package:the_base/features/bar_link/data/bar_socket.dart';
import 'package:the_base/features/bar_link/presentation/providers/bar_link_provider.dart';
import 'package:the_base/features/products/data/services/catalog_sync_service.dart';
import 'package:the_base/features/products/domain/catalog_sync.dart';
import 'package:the_base/features/products/presentation/widgets/catalog_auto_sync.dart';
import 'package:the_base/features/settings/presentation/providers/maintenance_providers.dart';

class _FakeSync implements CatalogSyncService {
  int installed = 8;
  CatalogSyncOutcome next = const CatalogUpToDate(8);
  int runs = 0;

  @override
  CatalogSyncInfo get info => CatalogSyncInfo(installedVersion: installed);

  @override
  Future<CatalogSyncOutcome> sync({
    bool force = false,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    runs++;
    if (next case CatalogUpdated(:final version)) installed = version;
    return next;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLink extends BarLinkNotifier {
  @override
  BarLinkState build() => const BarLinkState(
        config: BarLinkConfig(code: null, name: 'Camilo', deviceId: 'x'),
        connection: BarConnection.online,
      );
  void show(BarLinkState next) => state = next;
}

void main() {
  testWidgets('el menú se descarga cuando la barra avisa que cambió', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final sync = _FakeSync();
    final link = _FakeLink();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          catalogSyncServiceProvider.overrideWithValue(sync),
          barLinkProvider.overrideWith(() => link),
        ],
        child: const MaterialApp(home: CatalogAutoSync(child: SizedBox())),
      ),
    );
    await tester.pump();
    expect(sync.runs, 1); // Al abrir la app.
    BarLinkState state() => link.state;

    Future<void> after(BarLinkState next) async {
      link.show(next);
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
    }

    await after(state().copyWith(menuVersion: 8));
    expect(sync.runs, 1); // Es el que ya tiene.

    // Dos cambios seguidos son una sola descarga, que esta vez falla.
    sync.next = const CatalogOffline();
    link.show(state().copyWith(menuVersion: 9));
    await tester.pump(const Duration(seconds: 1));
    await after(state().copyWith(menuVersion: 10));
    expect(sync.runs, 2);

    // Al volver la conexión lo intenta de nuevo.
    sync.next = const CatalogUpdated(version: 10, updatedCount: 1, addedCount: 0);
    await after(state().copyWith(connection: BarConnection.offline));
    expect(sync.runs, 2);
    await after(state().copyWith(connection: BarConnection.online));
    expect(sync.runs, 3);
    await after(state().copyWith(connection: BarConnection.offline));
    await after(state().copyWith(connection: BarConnection.online));
    expect(sync.runs, 3);
    await tester.pump(const Duration(seconds: 10));
  });
}

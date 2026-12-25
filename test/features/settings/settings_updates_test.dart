import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_base/core/errors/result.dart';
import 'package:the_base/features/products/data/services/catalog_sync_service.dart';
import 'package:the_base/features/products/domain/entities/product_entity.dart';
import 'package:the_base/features/products/domain/repositories/i_product_repository.dart';
import 'package:the_base/features/settings/data/app_update_installer.dart';
import 'package:the_base/features/settings/data/app_update_service.dart';
import 'package:the_base/features/settings/domain/app_update.dart';
import 'package:the_base/features/settings/presentation/providers/maintenance_providers.dart';
import 'package:the_base/features/settings/presentation/widgets/settings_updates.dart';

class _Repo implements IProductRepository {
  @override
  Stream<List<ProductEntity>> watchAll() => Stream.value(const []);

  @override
  Future<Result<void>> bulkUpsert(List<ProductEntity> list) async => const Ok(null);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The test decides when the download advances and how it ends.
class _Installer implements AppUpdateInstaller {
  final result = <Completer<File>>[];
  late void Function(int, int?) progress;
  late DownloadCancel cancel;
  final installed = <String>[];

  @override
  Future<File> download(
    AppRelease release, {
    required void Function(int received, int? total) onProgress,
    required DownloadCancel cancel,
  }) {
    progress = onProgress;
    this.cancel = cancel;
    result.add(Completer());
    return result.last.future;
  }

  @override
  Future<void> install(File apk) async => installed.add(apk.path);
}

const _catalog = '{"version": 9, "products": [{"name": "Mojito", "price": 15000}]}';

String _release(String tag) => '{"tag_name": "$tag", "name": "Release $tag", '
    '"body": "Arreglos de tickets", "html_url": "https://x/r", '
    '"assets": [{"name": "app-release.apk", "browser_download_url": "https://x/app.apk"}]}';

Future<void> _pump(
  WidgetTester tester, {
  required String releaseJson,
  required List<Uri> opened,
  bool catalogFails = false,
  _Installer? installer,
}) async {
  SharedPreferences.setMockInitialValues({'thebase_seed_v': 8});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        catalogSyncServiceProvider.overrideWithValue(
          CatalogSyncService(
            repository: _Repo(),
            prefs: prefs,
            readCategoryOrder: () => const [],
            writeCategoryOrder: (_) {},
            fetcher: (url, timeout) async {
              if (catalogFails) throw Exception('sin red');
              return _catalog;
            },
          ),
        ),
        appUpdateServiceProvider.overrideWithValue(
          AppUpdateService(fetcher: (url, timeout) async => releaseJson),
        ),
        appUpdateInstallerProvider.overrideWithValue(installer ?? _Installer()),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              const CatalogSection(),
              AppUpdateSection(
                installedVersion: '1.15.1',
                opener: (url) async {
                  opened.add(url);
                  return true;
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<void> _drainToasts(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('es_CO'));

  testWidgets('actualizar menú muestra la versión y avisa el resultado', (tester) async {
    await _pump(tester, releaseJson: _release('v1.15.1'), opened: []);
    expect(find.text('CATÁLOGO REMOTO (PWA)'), findsOneWidget);
    expect(find.text('Versión instalada: v8'), findsOneWidget);
    expect(find.text('Pendiente de red'), findsOneWidget);

    await tester.tap(find.text('Actualizar menú ahora'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Menú v9: 1 nuevos'), findsOneWidget);
    expect(find.text('Versión instalada: v9'), findsOneWidget);
    expect(find.text('Pendiente de red'), findsNothing);
    await _drainToasts(tester);
  });

  testWidgets('un fallo de descarga del menú avisa con error', (tester) async {
    await _pump(tester, releaseJson: _release('v1.15.1'), opened: [], catalogFails: true);
    await tester.tap(find.text('Actualizar menú ahora'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('No se pudo actualizar el menú'), findsOneWidget);
    await _drainToasts(tester);
  });

  testWidgets('versión al día avisa con un toast', (tester) async {
    await _pump(tester, releaseJson: _release('v1.15.1'), opened: []);
    await tester.tap(find.text('Buscar actualización'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Ya tienes la última versión (v1.15.1)'), findsOneWidget);
    await _drainToasts(tester);
  });

  Future<void> openDialog(WidgetTester tester) async {
    await tester.tap(find.text('Buscar actualización'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('descarga con progreso dentro de la app y abre el instalador', (tester) async {
    final opened = <Uri>[];
    final installer = _Installer();
    await _pump(tester, releaseJson: _release('v1.16.0'), opened: opened, installer: installer);
    await openDialog(tester);
    expect(find.text('Nueva versión v1.16.0'), findsOneWidget);
    expect(find.text('Arreglos de tickets'), findsOneWidget);

    await tester.tap(find.text('Actualizar'));
    await tester.pump();
    installer.progress(12300000, 24600000);
    await tester.pump();
    expect(find.text('Descargando v1.16.0'), findsOneWidget);
    expect(find.text('12,3 de 24,6 MB (50 %)'), findsOneWidget);

    installer.result.last.complete(File('/x/the-base-1.16.0.apk'));
    await tester.pump();
    await tester.pump();
    expect(installer.installed, ['/x/the-base-1.16.0.apk']);
    expect(find.text('Lista para instalar'), findsOneWidget);
    // Cerrar el instalador sin querer no obliga a descargar otra vez.
    await tester.tap(find.text('Instalar'));
    await tester.pump();
    expect(installer.installed, hasLength(2));
    expect(opened, isEmpty);
  });

  testWidgets('se puede cancelar y volver a intentar desde Ajustes', (tester) async {
    final installer = _Installer();
    await _pump(tester, releaseJson: _release('v1.16.0'), opened: [], installer: installer);
    await openDialog(tester);
    await tester.tap(find.text('Actualizar'));
    await tester.pump();
    await tester.tap(find.text('Cancelar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(installer.cancel.isCancelled, isTrue);
    installer.result.last.completeError(const DownloadCancelled());
    await tester.pump();
    expect(find.text('Descargando v1.16.0'), findsNothing);
    expect(find.text('Actualizar a v1.16.0'), findsOneWidget);
  });

  testWidgets('si falla explica qué pasó, reintenta o usa el navegador', (tester) async {
    final opened = <Uri>[];
    final installer = _Installer();
    await _pump(tester, releaseJson: _release('v1.16.0'), opened: opened, installer: installer);
    await openDialog(tester);
    await tester.tap(find.text('Actualizar'));
    await tester.pump();
    installer.result.last.completeError(const SocketException('sin red'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Revisa el internet'), findsOneWidget);

    await tester.tap(find.text('Reintentar'));
    await tester.pump();
    installer.result.last.completeError(const DownloadCorrupt());
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('llegó dañada'), findsOneWidget);

    await tester.tap(find.text('Descargar por el navegador'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(opened.single.toString(), 'https://x/app.apk');
  });
}

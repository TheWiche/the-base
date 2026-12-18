import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_base/core/errors/result.dart';
import 'package:the_base/features/products/data/services/catalog_sync_service.dart';
import 'package:the_base/features/products/domain/entities/product_entity.dart';
import 'package:the_base/features/products/domain/repositories/i_product_repository.dart';
import 'package:the_base/features/settings/data/app_update_service.dart';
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

const _catalog = '{"version": 9, "products": [{"name": "Mojito", "price": 15000}]}';

String _release(String tag) => '{"tag_name": "$tag", "name": "Release $tag", '
    '"body": "Arreglos de tickets", "html_url": "https://x/r", '
    '"assets": [{"name": "app-release.apk", "browser_download_url": "https://x/app.apk"}]}';

Future<void> _pump(
  WidgetTester tester, {
  required String releaseJson,
  required List<Uri> opened,
  bool catalogFails = false,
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

  testWidgets('versión nueva abre el diálogo y descarga el APK', (tester) async {
    final opened = <Uri>[];
    await _pump(tester, releaseJson: _release('v1.16.0'), opened: opened);
    await tester.tap(find.text('Buscar actualización'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Nueva versión v1.16.0'), findsOneWidget);
    expect(find.text('Arreglos de tickets'), findsOneWidget);

    await tester.tap(find.text('Descargar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(opened.single.toString(), 'https://x/app.apk');
    expect(find.text('Nueva versión v1.16.0'), findsNothing);
    expect(find.text('Descargar v1.16.0'), findsOneWidget);
    expect(find.text('Hay una versión nueva disponible: v1.16.0.'), findsOneWidget);
  });
}

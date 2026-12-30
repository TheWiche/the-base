import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_base/core/errors/failures.dart';
import 'package:the_base/core/errors/result.dart';
import 'package:the_base/features/products/data/services/catalog_sync_service.dart';
import 'package:the_base/features/products/domain/catalog_sync.dart';
import 'package:the_base/features/products/domain/entities/product_entity.dart';
import 'package:the_base/features/products/domain/repositories/i_product_repository.dart';

ProductEntity _p(
  int id,
  String name,
  int price,
  String category, {
  bool available = true,
  bool liquor = false,
}) =>
    ProductEntity(
      id: id,
      name: name,
      price: price,
      category: category,
      isLiquor: liquor,
      isAvailable: available,
    );

Map<String, Object?> _json({
  int version = 8,
  List<String>? order,
  List<Map<String, Object?>>? products,
}) =>
    {
      'version': version,
      if (order != null) 'categoryOrder': order,
      'products': products ??
          [
            {'name': 'Mojito', 'price': 15000, 'category': 'Mojitos'},
            {'name': 'Aguila', 'price': 6000, 'category': 'Fría\'s'},
          ],
    };

class _FakeRepo implements IProductRepository {
  _FakeRepo(this.products);

  List<ProductEntity> products;
  List<ProductEntity> saved = [];
  bool fail = false;

  @override
  Stream<List<ProductEntity>> watchAll() => Stream.value(products);

  @override
  Future<Result<void>> bulkUpsert(List<ProductEntity> list) async {
    if (fail) return const Err(DatabaseFailure(message: 'boom'));
    saved = list;
    return const Ok(null);
  }

  final deleted = <int>[];

  @override
  Future<Result<void>> deleteProduct(int productId) async {
    deleted.add(productId);
    return const Ok(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('parseRemoteCatalog', () {
    test('normaliza productos válidos y descarta los inválidos', () {
      final payload = parseRemoteCatalog(
        _json(products: [
          {'name': '  Mojito ', 'price': 15000.9, 'category': ' Mojitos ', 'isLiquor': true},
          {'name': '', 'price': 1000},
          {'name': 'Sin precio'},
          {'name': 'Negativo', 'price': -1},
          {'name': 'Sin categoría', 'price': 500},
        ]),
      );
      expect(payload.products.map((p) => p.name), ['Mojito', 'Sin categoría']);
      expect(payload.products.first.price, 15000);
      expect(payload.products.first.category, 'Mojitos');
      expect(payload.products.first.isLiquor, isTrue);
      expect(payload.products.last.category, 'Otros');
      expect(payload.products.last.isAvailable, isTrue);
    });

    test('rechaza formatos inválidos', () {
      expect(() => parseRemoteCatalog('x'), throwsA(isA<CatalogFormatException>()));
      expect(() => parseRemoteCatalog({'version': 0, 'products': []}),
          throwsA(isA<CatalogFormatException>()));
      expect(() => parseRemoteCatalog({'version': 1}), throwsA(isA<CatalogFormatException>()));
      expect(() => parseRemoteCatalog({'version': 1, 'products': []}),
          throwsA(isA<CatalogFormatException>()));
    });

    test('la firma cambia solo si cambia el contenido', () {
      final a = parseRemoteCatalog(_json());
      final b = parseRemoteCatalog(_json());
      final c = parseRemoteCatalog(_json(products: [
        {'name': 'Mojito', 'price': 16000, 'category': 'Mojitos'},
      ]));
      expect(a.signature, b.signature);
      expect(a.signature, isNot(c.signature));
    });
  });

  group('mergeCatalog', () {
    test('actualiza precio, agrega nuevos y conserva productos propios', () {
      final payload = parseRemoteCatalog(_json(order: ['Mojitos', 'Fría\'s']));
      final merge = mergeCatalog(
        [
          _p(1, 'Mojito', 14000, 'Mojitos'),
          _p(2, 'Mi especial', 9000, 'Otros'),
        ],
        ['Fría\'s', 'Propia'],
        payload,
      );
      expect(merge.toUpdate.single.id, 1);
      expect(merge.toUpdate.single.price, 15000);
      expect(merge.toAdd.single.name, 'Aguila');
      expect(merge.toAdd.single.id, 0);
      expect(merge.toUpdate.any((p) => p.name == 'Mi especial'), isFalse);
      expect(merge.categoriesUpdated, isTrue);
      expect(merge.nextCategoryOrder, ['Mojitos', 'Fría\'s', 'Propia']);
    });

    test('borra lo que se quitó del menú, con su nombre como esté escrito', () {
      final payload = parseRemoteCatalog(_json(products: [
        {'name': 'Mojito', 'price': 15000, 'category': 'Mojitos'},
        {'name': 'Poker', 'price': 5000, 'isAvailable': false, 'removed': true},
      ]));
      expect(payload.products.single.name, 'Mojito');
      expect(payload.removed, ['Poker']);
      final merge = mergeCatalog(
        [_p(1, 'mojito', 15000, 'Mojitos'), _p(2, ' POKER ', 6000, 'Otra'), _p(3, 'Mío', 1, 'X')],
        const [],
        payload,
      );
      expect(merge.toDelete, [2]);
      expect(merge.toAdd, isEmpty);
      // Quitar algo también cambia la firma.
      final before = parseRemoteCatalog(_json(products: [
        {'name': 'Mojito', 'price': 15000, 'category': 'Mojitos'},
      ]));
      expect(payload.signature, isNot(before.signature));
    });

    test('conserva agotado local y respeta el agotado remoto', () {
      final local = [
        _p(1, 'Mojito', 14000, 'Mojitos', available: false),
        _p(2, 'Aguila', 6000, 'Fría\'s'),
      ];
      final keep = mergeCatalog(local, const [], parseRemoteCatalog(_json()));
      expect(keep.toUpdate.single.id, 1);
      expect(keep.toUpdate.single.isAvailable, isFalse);

      final remoteOff = mergeCatalog(
        local,
        const [],
        parseRemoteCatalog(_json(products: [
          {'name': 'Aguila', 'price': 6000, 'category': 'Fría\'s', 'isAvailable': false},
        ])),
      );
      expect(remoteOff.toUpdate.single.id, 2);
      expect(remoteOff.toUpdate.single.isAvailable, isFalse);
    });

    test('sin diferencias no hay nada que guardar', () {
      final merge = mergeCatalog(
        [_p(1, 'Mojito', 15000, 'Mojitos'), _p(2, 'Aguila', 6000, 'Fría\'s')],
        ['Mojitos', 'Fría\'s'],
        parseRemoteCatalog(_json(order: ['Mojitos', 'Fría\'s'])),
      );
      expect(merge.toUpdate, isEmpty);
      expect(merge.toAdd, isEmpty);
      expect(merge.categoriesUpdated, isFalse);
    });

    test('empareja por nombre aunque la categoría local sea otra', () {
      final merge = mergeCatalog(
        [_p(1, 'mojito', 15000, 'Cocteles')],
        const [],
        parseRemoteCatalog(_json(products: [
          {'name': 'Mojito', 'price': 15000, 'category': 'Mojitos'},
        ])),
      );
      expect(merge.toAdd, isEmpty);
      expect(merge.toUpdate.single.id, 1);
      expect(merge.toUpdate.single.category, 'Mojitos');
    });
  });

  group('CatalogSyncService', () {
    late _FakeRepo repo;
    late SharedPreferences prefs;
    late List<String> order;
    var body = '';
    Object? failure;

    CatalogSyncService build() => CatalogSyncService(
          repository: repo,
          prefs: prefs,
          readCategoryOrder: () => order,
          writeCategoryOrder: (o) => order = o,
          fetcher: (url, timeout) async {
            if (failure != null) throw failure!;
            return body;
          },
          clock: () => DateTime(2026, 12, 17, 10),
        );

    setUp(() async {
      SharedPreferences.setMockInitialValues({'thebase_seed_v': 7});
      prefs = await SharedPreferences.getInstance();
      repo = _FakeRepo([_p(1, 'Mojito', 14000, 'Mojitos')]);
      order = ['Fría\'s'];
      body = jsonEncode(_json(order: ['Mojitos', 'Fría\'s']));
      failure = null;
    });

    test('aplica el catálogo nuevo y guarda versión y orden', () async {
      final service = build();
      expect(service.info.installedVersion, 7);
      final res = await service.sync();
      expect(res, isA<CatalogUpdated>());
      res as CatalogUpdated;
      expect(res.version, 8);
      expect(res.updatedCount, 1);
      expect(res.addedCount, 1);
      expect(repo.saved.length, 2);
      expect(order, ['Mojitos', 'Fría\'s']);
      expect(res.changes, '1 actualizado, 1 nuevo');
      expect(service.info.installedVersion, 8);
      expect(service.info.lastSyncAt, DateTime(2026, 12, 17, 10));
    });

    test('lo que se quita en el panel se borra, y una copia vieja no lo devuelve', () async {
      final service = build();
      await service.sync();
      final old = body;
      repo.products = [_p(1, 'Mojito', 15000, 'Mojitos'), _p(2, 'Aguila', 6000, 'Fría\'s')];
      body = jsonEncode(_json(version: 9, products: [
        {'name': 'Mojito', 'price': 15000, 'category': 'Mojitos'},
        {'name': 'Aguila', 'price': 6000, 'isAvailable': false, 'removed': true},
      ]));
      final res = await service.sync() as CatalogUpdated;
      expect(repo.deleted, [2]);
      expect(res.changes, '1 retirado');

      repo.products = [_p(1, 'Mojito', 15000, 'Mojitos')];
      repo.saved = [];
      body = old;
      expect(await service.sync(), isA<CatalogUpToDate>());
      expect(repo.saved, isEmpty);
      expect(service.info.installedVersion, 9);
    });

    test('segunda vez queda al día; force vuelve a aplicar sin cambios', () async {
      final service = build();
      await service.sync();
      repo.products = [
        _p(1, 'Mojito', 15000, 'Mojitos'),
        _p(2, 'Aguila', 6000, 'Fría\'s'),
      ];
      repo.saved = [];
      final again = await service.sync();
      expect(again, isA<CatalogUpToDate>());
      expect(repo.saved, isEmpty);
      final forced = await service.sync(force: true);
      expect(forced, isA<CatalogUpToDate>());
    });

    test('sin red devuelve offline y no toca nada', () async {
      failure = const SocketException('sin red');
      expect(await build().sync(), isA<CatalogOffline>());
      failure = TimeoutException('lento');
      expect(await build().sync(), isA<CatalogOffline>());
      expect(repo.saved, isEmpty);
    });

    test('HTTP y JSON inválidos devuelven error legible', () async {
      failure = const HttpException('HTTP 404');
      final http = await build().sync();
      expect(http, isA<CatalogSyncError>());
      expect((http as CatalogSyncError).message, contains('HTTP 404'));

      failure = null;
      body = '{no es json';
      final bad = await build().sync();
      expect((bad as CatalogSyncError).message, 'Formato inválido en catalog.json');

      body = jsonEncode({'version': 3});
      final noProducts = await build().sync();
      expect((noProducts as CatalogSyncError).message, contains('"products"'));
    });

    test('retira los productos de fábrica antiguos una sola vez', () async {
      repo.products = [
        _p(1, 'Granizado Curacao', 12000, 'Granizados'),
        _p(2, 'Mojito', 14000, 'Mojitos'),
        _p(3, 'Mi especial', 9000, 'Otros'),
        _p(4, 'Cerveza Poker', 6000, 'Fría\'s'),
      ];
      final service = build();
      final res = await service.sync() as CatalogUpdated;
      expect(res.removedCount, 2);
      expect(repo.deleted, [1, 4]);
      expect(prefs.getBool(kLegacyPurgedKey), isTrue);

      repo.deleted.clear();
      await service.sync(force: true);
      expect(repo.deleted, isEmpty);
    });

    test('no retira un producto de fábrica si el catálogo lo incluye', () async {
      repo.products = [_p(1, 'Mojito', 14000, 'Mojitos')];
      body = jsonEncode(_json(products: [
        {'name': 'Mojito', 'price': 15000, 'category': 'Mojitos'},
      ]));
      await prefs.setBool(kLegacyPurgedKey, false);
      final res = await build().sync();
      expect(repo.deleted, isEmpty);
      expect(res, isA<CatalogUpdated>());
    });

    test('el catálogo empaquetado en la app es válido', () {
      final text = File('assets/catalog/catalog.json').readAsStringSync();
      final payload = parseRemoteCatalog(jsonDecode(text));
      expect(payload.products.length, greaterThan(30));
      expect(payload.categoryOrder, isNotEmpty);
    });

    test('un fallo al guardar no marca la versión como instalada', () async {
      repo.fail = true;
      final service = build();
      expect(await service.sync(), isA<CatalogSyncError>());
      expect(service.info.installedVersion, 7);
    });
  });
}

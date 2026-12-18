import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:isar/isar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/constants/product_categories.dart';
import '../../../../core/database/isar_service.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/errors/result.dart';
import '../../domain/catalog_sync.dart';
import '../../domain/entities/product_entity.dart';
import '../../domain/repositories/i_product_repository.dart';
import '../models/product.dart';
import '../services/catalog_sync_service.dart'
    show kBundledCatalogAsset, kCatalogVersionKey, kLegacyPurgedKey;

final class ProductRepositoryImpl implements IProductRepository {
  // ── Seed ──────────────────────────────────────────────────────────────────

  /// Primer arranque: carga el menú desde el `catalog.json` empaquetado (el mismo
  /// archivo de la PWA). Después, [CatalogSyncService] lo mantiene al día por red.
  @override
  Future<void> seedIfEmpty() async {
    final count = await IsarService.db.products.count();
    if (count > 0) return;

    final text = await rootBundle.loadString(kBundledCatalogAsset);
    final payload = parseRemoteCatalog(jsonDecode(text));

    await IsarService.write((isar) async {
      await isar.products.putAll([
        for (final e in payload.products)
          Product()
            ..name = e.name
            ..price = e.price
            ..category = e.category
            ..subcategory = e.subcategory
            ..isLiquor = e.isLiquor
            ..isAvailable = e.isAvailable
            ..isComposable = e.isComposable
            ..baseCategories = e.baseCategories
            ..defaultNotes = e.defaultNotes,
      ]);
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(kCatalogVersionKey, payload.version);
    // Instalación nueva: no hay productos de fábrica antiguos que limpiar.
    await prefs.setBool(kLegacyPurgedKey, true);
    final order = payload.categoryOrder;
    if (order != null && order.isNotEmpty && prefs.getString('thebase_category_order') == null) {
      await prefs.setString('thebase_category_order', jsonEncode(order));
    }
    debugPrint('[ProductRepository] Seeded ${payload.products.length} products '
        '(catálogo v${payload.version}).');
  }

  @override
  Stream<List<ProductEntity>> watchAll() {
    return IsarService.db.products.where().watch(fireImmediately: true).map((list) {
      final sorted = [...list]..sort((a, b) {
          final ci = categorySortIndex(a.category).compareTo(categorySortIndex(b.category));
          if (ci != 0) return ci;
          final si = (a.subcategory ?? '').compareTo(b.subcategory ?? '');
          return si != 0 ? si : a.name.compareTo(b.name);
        });
      return sorted.map(_toEntity).toList();
    });
  }

  @override
  Future<Result<void>> toggleAvailability(int productId) async {
    try {
      await IsarService.write((isar) async {
        final product = await isar.products.get(productId);
        if (product == null) return;
        product.isAvailable = !product.isAvailable;
        await isar.products.put(product);
      });
      return const Ok(null);
    } catch (e, st) {
      return Err(DatabaseFailure(
        message: 'No se pudo actualizar disponibilidad: $e',
        stackTrace: st,
      ));
    }
  }

  // ── CRUD ────────────────────────────────────────────────────────────────────

  @override
  Future<Result<int>> addProduct({
    required String name,
    required int price,
    required String category,
    String? subcategory,
    required bool isLiquor,
    bool isComposable = false,
    List<String> baseCategories = const [],
    List<String> defaultNotes = const [],
  }) async {
    try {
      late int newId;
      await IsarService.write((isar) async {
        final product = Product()
          ..name = name.trim()
          ..price = price
          ..category = category.trim()
          ..subcategory = _clean(subcategory)
          ..isLiquor = isLiquor
          ..isComposable = isComposable
          ..baseCategories = baseCategories
          ..defaultNotes = defaultNotes
          ..isAvailable = true;
        newId = await isar.products.put(product);
      });
      return Ok(newId);
    } catch (e, st) {
      return Err(DatabaseFailure(
        message: 'No se pudo crear el producto: $e',
        stackTrace: st,
      ));
    }
  }

  @override
  Future<Result<void>> updateProduct({
    required int id,
    required String name,
    required int price,
    required String category,
    String? subcategory,
    required bool isLiquor,
    bool isComposable = false,
    List<String> baseCategories = const [],
    List<String> defaultNotes = const [],
  }) async {
    try {
      await IsarService.write((isar) async {
        final product = await isar.products.get(id);
        if (product == null) return;
        product
          ..name = name.trim()
          ..price = price
          ..category = category.trim()
          ..subcategory = _clean(subcategory)
          ..isLiquor = isLiquor
          ..isComposable = isComposable
          ..baseCategories = baseCategories
          ..defaultNotes = defaultNotes;
        await isar.products.put(product);
      });
      return const Ok(null);
    } catch (e, st) {
      return Err(DatabaseFailure(
        message: 'No se pudo actualizar el producto: $e',
        stackTrace: st,
      ));
    }
  }

  @override
  Future<Result<void>> deleteProduct(int productId) async {
    try {
      await IsarService.write((isar) async {
        await isar.products.delete(productId);
      });
      return const Ok(null);
    } catch (e, st) {
      return Err(DatabaseFailure(
        message: 'No se pudo eliminar el producto: $e',
        stackTrace: st,
      ));
    }
  }

  @override
  Future<Result<void>> renameCategory(String from, String to) async {
    final target = to.trim();
    if (target.isEmpty || target == from) return const Ok(null);
    try {
      await IsarService.write((isar) async {
        final affected = await isar.products.filter().categoryEqualTo(from).findAll();
        for (final p in affected) {
          p.category = target;
        }
        if (affected.isNotEmpty) await isar.products.putAll(affected);
      });
      return const Ok(null);
    } catch (e, st) {
      return Err(DatabaseFailure(
        message: 'No se pudo renombrar la categoría: $e',
        stackTrace: st,
      ));
    }
  }

  @override
  Future<Result<void>> bulkUpsert(List<ProductEntity> products) async {
    if (products.isEmpty) return const Ok(null);
    try {
      await IsarService.write((isar) async {
        final models = <Product>[];
        for (final e in products) {
          final model = e.id > 0 ? await isar.products.get(e.id) : null;
          final p = model ?? Product();
          p
            ..name = e.name
            ..price = e.price
            ..category = e.category
            ..subcategory = e.subcategory
            ..isLiquor = e.isLiquor
            ..isAvailable = e.isAvailable
            ..isComposable = e.isComposable
            ..baseCategories = e.baseCategories
            ..defaultNotes = e.defaultNotes;
          models.add(p);
        }
        await isar.products.putAll(models);
      });
      return const Ok(null);
    } catch (e, st) {
      return Err(DatabaseFailure(
        message: 'No se pudo actualizar el menú: $e',
        stackTrace: st,
      ));
    }
  }

  static String? _clean(String? s) {
    final t = s?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  // ── Mapping ───────────────────────────────────────────────────────────────

  static ProductEntity _toEntity(Product p) => ProductEntity(
        id: p.id,
        name: p.name,
        price: p.price,
        category: p.category,
        subcategory: p.subcategory,
        isLiquor: p.isLiquor,
        isAvailable: p.isAvailable,
        isComposable: p.isComposable,
        baseCategories: p.baseCategories,
        defaultNotes: p.defaultNotes,
      );
}

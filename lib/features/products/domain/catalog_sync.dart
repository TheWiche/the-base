import 'dart:convert';

import 'entities/product_entity.dart';

/// El menú del bar (`catalog.json`): versión, orden de categorías y productos
/// oficiales. Se valida igual que `parseRemoteCatalogPayload` de la PWA.
class RemoteCatalogPayload {
  const RemoteCatalogPayload({
    required this.version,
    required this.products,
    this.removed = const [],
    this.categoryOrder,
  });

  final int version;
  final List<String>? categoryOrder;

  /// Productos ya normalizados (`id` 0 = aún sin guardar).
  final List<ProductEntity> products;

  /// Nombres de lo que se quitó del menú: hay que borrarlo de los celulares que lo tengan.
  final List<String> removed;

  /// Firma estable del contenido (versión + orden + productos).
  String get signature {
    final canonical = jsonEncode({
      'version': version,
      'categoryOrder': categoryOrder ?? const <String>[],
      'products': [
        for (final p in products)
          [
            p.name,
            p.price,
            p.category,
            p.subcategory,
            p.isLiquor,
            p.isAvailable,
            p.isComposable,
            p.baseCategories,
            p.defaultNotes,
          ],
      ],
      if (removed.isNotEmpty) 'removed': removed,
    });
    return '$version:${_fnv1a64(canonical)}';
  }
}

/// Dos pasadas de FNV-1a de 32 bits (semillas distintas) en hexadecimal:
/// suficiente para detectar cambios de contenido.
String _fnv1a64(String input) {
  final bytes = utf8.encode(input);
  String run(int seed) {
    var hash = seed;
    for (final unit in bytes) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  return run(0x811c9dc5) + run(0x9747b28c);
}

/// Resultado de una sincronización (`CatalogSyncOutcome` de la PWA).
sealed class CatalogSyncOutcome {
  const CatalogSyncOutcome();
}

final class CatalogUpdated extends CatalogSyncOutcome {
  const CatalogUpdated({
    required this.version,
    required this.updatedCount,
    required this.addedCount,
    this.removedCount = 0,
  });

  final int version;
  final int updatedCount;
  final int addedCount;

  /// Lo que se quitó del menú, y los productos de fábrica antiguos que ya no están en él.
  final int removedCount;

  /// "2 actualizados, 1 nuevo": lo que cambió, para los avisos.
  String get changes {
    String? part(int n, String one) => n == 0 ? null : '$n $one${n == 1 ? '' : 's'}';
    return [
      part(updatedCount, 'actualizado'),
      part(addedCount, 'nuevo'),
      part(removedCount, 'retirado'),
    ].nonNulls.join(', ');
  }
}

final class CatalogUpToDate extends CatalogSyncOutcome {
  const CatalogUpToDate(this.version);

  final int version;
}

final class CatalogOffline extends CatalogSyncOutcome {
  const CatalogOffline();
}

final class CatalogSyncError extends CatalogSyncOutcome {
  const CatalogSyncError(this.message);

  final String message;
}

class CatalogFormatException implements Exception {
  const CatalogFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Llave de comparación de nombres: sin espacios sobrantes y en minúsculas.
String normalizeCatalogKey(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

String? _optionalString(Object? value) {
  if (value is! String) return null;
  final t = value.trim();
  return t.isEmpty ? null : t;
}

List<String> _stringList(Object? value) => value is List
    ? [
        for (final e in value)
          if ('$e'.trim().isNotEmpty) '$e'.trim(),
      ]
    : <String>[];

ProductEntity? _normalizeProduct(Object? raw) {
  if (raw is! Map) return null;
  final name = _optionalString(raw['name']);
  final price = raw['price'] is num ? (raw['price'] as num) : num.tryParse('${raw['price']}');
  if (name == null || price == null || !price.isFinite || price < 0) return null;
  return ProductEntity(
    id: 0,
    name: name,
    price: price.truncate(),
    category: _optionalString(raw['category']) ?? 'Otros',
    subcategory: _optionalString(raw['subcategory']),
    isLiquor: raw['isLiquor'] == true,
    isAvailable: raw['isAvailable'] != false,
    isComposable: raw['isComposable'] == true,
    baseCategories: _stringList(raw['baseCategories']),
    defaultNotes: _stringList(raw['defaultNotes']),
  );
}

/// Valida un JSON no confiable (`parseRemoteCatalogPayload` de la PWA).
RemoteCatalogPayload parseRemoteCatalog(Object? raw) {
  if (raw is! Map) throw const CatalogFormatException('Formato inválido en catalog.json');
  final version =
      raw['version'] is num ? (raw['version'] as num) : num.tryParse('${raw['version']}');
  if (version == null || !version.isFinite || version < 1) {
    throw const CatalogFormatException('catalog.json debe definir un número "version" válido');
  }
  final rawProducts = raw['products'];
  if (rawProducts is! List) {
    throw const CatalogFormatException('catalog.json debe incluir el arreglo "products"');
  }
  bool isRemoved(Object? p) => p is Map && p['removed'] == true;
  final products = [
    for (final p in rawProducts)
      if (!isRemoved(p))
        if (_normalizeProduct(p) case final product?) product,
  ];
  if (products.isEmpty) {
    throw const CatalogFormatException('catalog.json no contiene productos válidos');
  }
  final order = raw['categoryOrder'] is List ? _stringList(raw['categoryOrder']) : null;
  return RemoteCatalogPayload(
    version: version.truncate(),
    categoryOrder: order,
    products: products,
    removed: [
      for (final p in rawProducts)
        if (isRemoved(p))
          if (_normalizeProduct(p) case final product?) product.name,
    ],
  );
}

/// Resultado de combinar el catálogo remoto con el menú local.
class CatalogMerge {
  const CatalogMerge({
    required this.toUpdate,
    required this.toAdd,
    required this.toDelete,
    required this.nextCategoryOrder,
    required this.categoriesUpdated,
  });

  final List<ProductEntity> toUpdate;
  final List<ProductEntity> toAdd;
  final List<int> toDelete;
  final List<String> nextCategoryOrder;
  final bool categoriesUpdated;

  int get updatedCount => toUpdate.length;
  int get addedCount => toAdd.length;
}

bool _sameList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Mezcla inteligente (`mergeCatalogIntelligently` de la PWA):
/// - actualiza nombre, precio, categoría, licor, combinable y notas oficiales;
/// - conserva los productos propios del mesero que no están en el catálogo;
/// - conserva "Agotado" salvo que el catálogo remoto lo deshabilite;
/// - borra lo que se quitó del menú.
CatalogMerge mergeCatalog(
  List<ProductEntity> existing,
  List<String> existingCategoryOrder,
  RemoteCatalogPayload payload,
) {
  final byNameAndCat = <String, ProductEntity>{};
  final byName = <String, List<ProductEntity>>{};
  for (final p in existing) {
    byNameAndCat['${normalizeCatalogKey(p.name)}::${normalizeCatalogKey(p.category)}'] = p;
    byName.putIfAbsent(normalizeCatalogKey(p.name), () => []).add(p);
  }

  final matched = <int>{};
  final toUpdate = <ProductEntity>[];
  final toAdd = <ProductEntity>[];

  for (final incoming in payload.products) {
    final exactKey =
        '${normalizeCatalogKey(incoming.name)}::${normalizeCatalogKey(incoming.category)}';
    var match = byNameAndCat[exactKey];
    if (match != null && matched.contains(match.id)) match = null;
    match ??= (byName[normalizeCatalogKey(incoming.name)] ?? const <ProductEntity>[])
        .where((c) => !matched.contains(c.id))
        .firstOrNull;

    if (match == null) {
      toAdd.add(incoming);
      continue;
    }
    matched.add(match.id);
    final mergedAvailable = incoming.isAvailable ? match.isAvailable : false;
    final changed = match.name != incoming.name ||
        match.price != incoming.price ||
        match.category != incoming.category ||
        match.subcategory != incoming.subcategory ||
        match.isLiquor != incoming.isLiquor ||
        match.isAvailable != mergedAvailable ||
        match.isComposable != incoming.isComposable ||
        !_sameList(match.baseCategories, incoming.baseCategories) ||
        !_sameList(match.defaultNotes, incoming.defaultNotes);
    if (changed) {
      toUpdate.add(
        ProductEntity(
          id: match.id,
          name: incoming.name,
          price: incoming.price,
          category: incoming.category,
          subcategory: incoming.subcategory,
          isLiquor: incoming.isLiquor,
          isAvailable: mergedAvailable,
          isComposable: incoming.isComposable,
          baseCategories: incoming.baseCategories,
          defaultNotes: incoming.defaultNotes,
        ),
      );
    }
  }

  final removed = payload.removed.map(normalizeCatalogKey).toSet();
  final toDelete = [
    for (final p in existing)
      if (removed.contains(normalizeCatalogKey(p.name)) && !matched.contains(p.id)) p.id,
  ];

  var nextOrder = List<String>.from(existingCategoryOrder);
  var categoriesUpdated = false;
  final official = payload.categoryOrder;
  if (official != null && official.isNotEmpty) {
    final officialSet = official.toSet();
    final merged = [
      ...official,
      ...existingCategoryOrder.where((c) => !officialSet.contains(c)),
    ];
    if (!_sameList(merged, existingCategoryOrder)) {
      nextOrder = merged;
      categoriesUpdated = true;
    }
  }

  return CatalogMerge(
    toUpdate: toUpdate,
    toAdd: toAdd,
    toDelete: toDelete,
    nextCategoryOrder: nextOrder,
    categoriesUpdated: categoriesUpdated,
  );
}

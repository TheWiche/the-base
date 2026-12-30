import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/errors/result.dart';
import '../../../bar_link/domain/bar_link.dart';
import '../../domain/catalog_sync.dart';
import '../../domain/legacy_seed_names.dart';
import '../../domain/repositories/i_product_repository.dart';

/// El menú lo guarda el servidor de la barra, y se cambia en el panel de administración.
const String kCatalogUrl = '$kBarServerUrl/catalog.json';

/// `catalog.json` empaquetado en la app (copia del de la PWA) para el primer arranque.
const String kBundledCatalogAsset = 'assets/catalog/catalog.json';

const _kSeedVersionKey = 'thebase_seed_v';
const kCatalogVersionKey = 'thebase_catalog_version';

/// Marca que ya se limpiaron los productos de fábrica de versiones anteriores.
const kLegacyPurgedKey = 'thebase_legacy_seed_purged';
const _kSignatureKey = 'thebase_catalog_signature';
const _kLastSyncKey = 'thebase_catalog_synced_at';

/// Descarga el texto de [url]; lanza [SocketException] / [TimeoutException] sin red.
typedef CatalogFetcher = Future<String> Function(Uri url, Duration timeout);

Future<String> fetchCatalogText(Uri url, Duration timeout) async {
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final request = await client.getUrl(url).timeout(timeout);
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    final response = await request.close().timeout(timeout);
    if (response.statusCode != 200) {
      await response.drain<void>();
      throw HttpException('HTTP ${response.statusCode}');
    }
    return await response.transform(utf8.decoder).join().timeout(timeout);
  } finally {
    client.close(force: true);
  }
}

/// Estado guardado de la última sincronización.
class CatalogSyncInfo {
  const CatalogSyncInfo({required this.installedVersion, this.lastSyncAt});

  final int installedVersion;
  final DateTime? lastSyncAt;
}

/// Sincroniza el menú con el del bar (`syncCatalogFromNetwork` + `applyCatalogPayload`
/// de la PWA) sin perder productos propios ni agotados.
class CatalogSyncService {
  CatalogSyncService({
    required this.repository,
    required this.prefs,
    required this.readCategoryOrder,
    required this.writeCategoryOrder,
    this.fetcher = fetchCatalogText,
    this.url = kCatalogUrl,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final IProductRepository repository;
  final SharedPreferences prefs;
  final List<String> Function() readCategoryOrder;
  final void Function(List<String> order) writeCategoryOrder;
  final CatalogFetcher fetcher;
  final String url;
  final DateTime Function() _clock;

  CatalogSyncInfo get info {
    final seed = prefs.getInt(_kSeedVersionKey) ?? 0;
    final remote = prefs.getInt(kCatalogVersionKey) ?? 0;
    final at = prefs.getInt(_kLastSyncKey);
    return CatalogSyncInfo(
      installedVersion: seed > remote ? seed : remote,
      lastSyncAt: at == null ? null : DateTime.fromMillisecondsSinceEpoch(at),
    );
  }

  /// [force] = botón "Actualizar menú ahora": aplica aunque nada haya cambiado.
  Future<CatalogSyncOutcome> sync({
    bool force = false,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final String text;
    try {
      final stamp = _clock().millisecondsSinceEpoch;
      text = await fetcher(Uri.parse('$url?t=$stamp'), timeout);
    } on SocketException {
      return const CatalogOffline();
    } on TimeoutException {
      return const CatalogOffline();
    } on HandshakeException {
      return const CatalogOffline();
    } on HttpException catch (e) {
      return CatalogSyncError('No se pudo descargar catalog.json (${e.message})');
    } catch (e) {
      return CatalogSyncError('No se pudo actualizar el menú: $e');
    }

    final RemoteCatalogPayload payload;
    try {
      payload = parseRemoteCatalog(jsonDecode(text));
    } on CatalogFormatException catch (e) {
      return CatalogSyncError(e.message);
    } on FormatException {
      return const CatalogSyncError('Formato inválido en catalog.json');
    }
    return _apply(payload, force: force);
  }

  Future<CatalogSyncOutcome> _apply(RemoteCatalogPayload payload, {required bool force}) async {
    final current = info.installedVersion;
    final signature = payload.signature;
    final purgeLegacy = !(prefs.getBool(kLegacyPurgedKey) ?? false);
    // Cada cambio en el panel sube la versión: una menor es una copia vieja del menú.
    final shouldRun = force ||
        purgeLegacy ||
        (payload.version >= current && prefs.getString(_kSignatureKey) != signature);
    if (!shouldRun) return CatalogUpToDate(current);

    final existing = await repository.watchAll().first;
    final merge = mergeCatalog(existing, readCategoryOrder(), payload);

    final saved = await repository.bulkUpsert([...merge.toUpdate, ...merge.toAdd]);
    if (saved case Err(:final failure)) return CatalogSyncError(failure.message);

    var removed = 0;
    for (final id in merge.toDelete) {
      if (await repository.deleteProduct(id) is Ok) removed++;
    }
    if (purgeLegacy) {
      final official = {for (final p in payload.products) normalizeCatalogKey(p.name)};
      for (final p in existing) {
        final key = normalizeCatalogKey(p.name);
        if (!kLegacySeedNames.contains(key) || official.contains(key)) continue;
        final deleted = await repository.deleteProduct(p.id);
        if (deleted is Ok) removed++;
      }
      await prefs.setBool(kLegacyPurgedKey, true);
    }

    if (merge.categoriesUpdated) writeCategoryOrder(merge.nextCategoryOrder);
    final version = payload.version > current ? payload.version : current;
    await prefs.setInt(kCatalogVersionKey, version);
    await prefs.setString(_kSignatureKey, signature);
    await prefs.setInt(_kLastSyncKey, _clock().millisecondsSinceEpoch);

    if (merge.updatedCount == 0 &&
        merge.addedCount == 0 &&
        removed == 0 &&
        !merge.categoriesUpdated) {
      return CatalogUpToDate(version);
    }
    return CatalogUpdated(
      version: version,
      updatedCount: merge.updatedCount,
      addedCount: merge.addedCount,
      removedCount: removed,
    );
  }
}

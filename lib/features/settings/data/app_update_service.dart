import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import '../../products/data/services/catalog_sync_service.dart';
import '../domain/app_update.dart';

/// Último release publicado de la app.
const String kLatestReleaseUrl = 'https://api.github.com/repos/TheWiche/the-base/releases/latest';

/// Busca en GitHub si hay una versión más nueva que la instalada.
class AppUpdateService {
  AppUpdateService({this.fetcher = fetchCatalogText, this.url = kLatestReleaseUrl, Abi? abi})
      : abi = abi ?? Abi.current();

  final CatalogFetcher fetcher;
  final String url;

  /// Procesador de la app instalada: con él se elige el APK.
  final Abi abi;

  Future<AppUpdateOutcome> check(
    String installedVersion, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final String text;
    try {
      text = await fetcher(Uri.parse(url), timeout);
    } on SocketException {
      return const AppUpdateOffline();
    } on TimeoutException {
      return const AppUpdateOffline();
    } on HandshakeException {
      return const AppUpdateOffline();
    } on HttpException catch (e) {
      return AppUpdateError('No se pudo consultar la última versión (${e.message})');
    } catch (e) {
      return AppUpdateError('No se pudo consultar la última versión: $e');
    }

    final AppRelease release;
    try {
      release = parseRelease(jsonDecode(text), abi);
    } on FormatException catch (e) {
      return AppUpdateError(e.message);
    }
    if (compareVersions(release.version, installedVersion) > 0) {
      return AppUpdateAvailable(release);
    }
    return AppUpToDate(installedVersion);
  }

  static AppRelease parseRelease(Object? raw, Abi abi) {
    if (raw is! Map) throw const FormatException('Respuesta inválida del servidor de versiones');
    final tag = raw['tag_name'];
    if (tag is! String || parseVersion(tag) == null) {
      throw const FormatException('El release no tiene un número de versión válido');
    }
    final assets = raw['assets'];
    final apk = chooseApk(
      [if (assets is List) ...assets.map(_parseApk).nonNulls],
      abi,
    );
    final page = raw['html_url'];
    final pageUrl = page is String ? page : null;
    if (apk == null && pageUrl == null) {
      throw const FormatException('El release no tiene enlace de descarga');
    }
    return AppRelease(
      version: tag.trim().replaceFirst(RegExp(r'^[vV]'), ''),
      name: raw['name'] is String ? raw['name'] as String : tag,
      notes: raw['body'] is String ? (raw['body'] as String).trim() : '',
      pageUrl: pageUrl,
      apk: apk,
    );
  }

  static ApkAsset? _parseApk(Object? raw) {
    if (raw is! Map) return null;
    final name = raw['name'];
    final link = raw['browser_download_url'];
    if (name is! String || !name.toLowerCase().endsWith('.apk')) return null;
    if (link is! String || link.isEmpty) return null;
    final size = raw['size'];
    final digest = raw['digest'];
    return ApkAsset(
      name: name,
      url: link,
      size: size is int ? size : null,
      sha256: digest is String && digest.startsWith('sha256:') ? digest.substring(7) : null,
    );
  }
}

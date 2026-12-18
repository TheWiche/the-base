import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../products/data/services/catalog_sync_service.dart';
import '../domain/app_update.dart';

/// Último release publicado de la app.
const String kLatestReleaseUrl = 'https://api.github.com/repos/TheWiche/the-base/releases/latest';

/// Busca en GitHub si hay una versión más nueva que la instalada.
class AppUpdateService {
  AppUpdateService({this.fetcher = fetchCatalogText, this.url = kLatestReleaseUrl});

  final CatalogFetcher fetcher;
  final String url;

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
      release = parseRelease(jsonDecode(text));
    } on FormatException catch (e) {
      return AppUpdateError(e.message);
    }
    if (compareVersions(release.version, installedVersion) > 0) {
      return AppUpdateAvailable(release);
    }
    return AppUpToDate(installedVersion);
  }

  static AppRelease parseRelease(Object? raw) {
    if (raw is! Map) throw const FormatException('Respuesta inválida del servidor de versiones');
    final tag = raw['tag_name'];
    if (tag is! String || parseVersion(tag) == null) {
      throw const FormatException('El release no tiene un número de versión válido');
    }
    String? apk;
    final assets = raw['assets'];
    if (assets is List) {
      for (final a in assets) {
        if (a is Map && '${a['name']}'.toLowerCase().endsWith('.apk')) {
          final link = a['browser_download_url'];
          if (link is String && link.isNotEmpty) {
            apk = link;
            break;
          }
        }
      }
    }
    final page = raw['html_url'];
    final link = apk ?? (page is String ? page : null);
    if (link == null) throw const FormatException('El release no tiene enlace de descarga');
    return AppRelease(
      version: tag.trim().replaceFirst(RegExp(r'^[vV]'), ''),
      name: raw['name'] is String ? raw['name'] as String : tag,
      notes: raw['body'] is String ? (raw['body'] as String).trim() : '',
      downloadUrl: link,
    );
  }
}

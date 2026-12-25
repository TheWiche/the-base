import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/services/device_channel.dart';
import '../domain/app_update.dart';

/// Stops a download that is in progress.
class DownloadCancel {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

class DownloadCancelled implements Exception {
  const DownloadCancelled();
}

/// The file is not the one that was published.
class DownloadCorrupt implements Exception {
  const DownloadCorrupt();
}

/// Downloads the new APK without leaving the app and hands it to Android's installer.
class AppUpdateInstaller {
  AppUpdateInstaller({Future<Directory> Function()? baseDir})
      : _baseDir = baseDir ?? getTemporaryDirectory;

  static const _stalled = Duration(seconds: 30);

  final Future<Directory> Function() _baseDir;

  /// [onProgress] gets the bytes received and the total (null when it is not known).
  Future<File> download(
    AppRelease release, {
    required void Function(int received, int? total) onProgress,
    required DownloadCancel cancel,
  }) async {
    final apk = release.apk!;
    // Same folder name as in res/xml/update_paths.xml.
    final dir = Directory('${(await _baseDir()).path}/updates');
    final file = File('${dir.path}/the-base-${release.version}.apk');
    // Already downloaded: Android was asking for permission, or the installer was closed.
    if (await file.exists() && await _isIntact(file, apk)) return file;
    if (await dir.exists()) await dir.delete(recursive: true);
    await dir.create(recursive: true);

    final part = File('${file.path}.part');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    final IOSink sink = part.openWrite();
    try {
      final request = await client.getUrl(Uri.parse(apk.url));
      final response = await request.close().timeout(_stalled);
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final total = apk.size ?? (response.contentLength > 0 ? response.contentLength : null);
      var received = 0;
      await for (final chunk in response.timeout(_stalled)) {
        if (cancel.isCancelled) throw const DownloadCancelled();
        sink.add(chunk);
        received += chunk.length;
        onProgress(received, total);
      }
      await sink.flush();
    } finally {
      await sink.close();
      client.close(force: true);
    }
    if (cancel.isCancelled) throw const DownloadCancelled();
    if (!await _isIntact(part, apk)) throw const DownloadCorrupt();
    return part.rename(file.path);
  }

  Future<void> install(File apk) => DeviceChannel.installApk(apk.path);

  static Future<bool> _isIntact(File file, ApkAsset apk) async {
    if (apk.size != null && await file.length() != apk.size) return false;
    if (apk.sha256 == null) return true;
    return (await sha256.bind(file.openRead()).first).toString() == apk.sha256;
  }
}

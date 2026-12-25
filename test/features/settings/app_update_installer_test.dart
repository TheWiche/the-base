import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_base/features/settings/data/app_update_installer.dart';
import 'package:the_base/features/settings/domain/app_update.dart';

void main() {
  final bytes = List<int>.generate(300000, (i) => i % 251);
  late HttpServer server;
  late Directory cache;
  late AppUpdateInstaller installer;
  var requests = 0;
  var status = 200;

  setUp(() async {
    requests = 0;
    status = 200;
    cache = Directory.systemTemp.createTempSync('update');
    installer = AppUpdateInstaller(baseDir: () async => cache);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final response = request.response;
      if (request.uri.path == '/link') {
        // GitHub always answers with a redirect to its storage.
        await response.redirect(Uri.parse('http://127.0.0.1:${server.port}/file'));
        return;
      }
      requests++;
      response.statusCode = status;
      for (var i = 0; i < bytes.length; i += 50000) {
        response.add(bytes.sublist(i, i + 50000));
        await response.flush();
      }
      await response.close();
    });
  });
  tearDown(() async {
    await server.close(force: true);
    cache.deleteSync(recursive: true);
  });

  AppRelease release({String version = '1.18.0', String? hash, int? size}) => AppRelease(
        version: version,
        name: '',
        notes: '',
        pageUrl: null,
        apk: ApkAsset(
          name: 'a.apk',
          url: 'http://127.0.0.1:${server.port}/link',
          size: size ?? bytes.length,
          sha256: hash ?? sha256.convert(bytes).toString(),
        ),
      );
  Future<File> download(AppRelease r, {DownloadCancel? cancel, void Function(int)? onBytes}) =>
      installer.download(
        r,
        cancel: cancel ?? DownloadCancel(),
        onProgress: (received, _) => onBytes?.call(received),
      );
  List<String> files() => [
        for (final f in cache.listSync(recursive: true).whereType<File>()) f.uri.pathSegments.last,
      ];

  test('downloads the file reporting progress and does not download it twice', () async {
    final progress = <int>[];
    final file = await download(release(), onBytes: progress.add);
    expect(await file.readAsBytes(), bytes);
    expect(progress.last, bytes.length);
    expect(progress.length, greaterThan(1));

    expect((await download(release())).path, file.path);
    expect(requests, 1);

    // The next version replaces it: old installers do not pile up.
    await download(release(version: '1.19.0'));
    expect(files(), ['the-base-1.19.0.apk']);
  });

  test('refuses a damaged or incomplete file', () async {
    await expectLater(download(release(hash: 'otra')), throwsA(isA<DownloadCorrupt>()));
    await expectLater(download(release(size: 7)), throwsA(isA<DownloadCorrupt>()));
    expect(files().where((f) => f.endsWith('.apk')), isEmpty);
  });

  test('stops when cancelled and fails on a server error', () async {
    final cancel = DownloadCancel();
    await expectLater(
      download(release(), cancel: cancel, onBytes: (_) => cancel.cancel()),
      throwsA(isA<DownloadCancelled>()),
    );
    status = 500;
    await expectLater(download(release()), throwsA(isA<HttpException>()));
    expect(files().where((f) => f.endsWith('.apk')), isEmpty);
  });
}

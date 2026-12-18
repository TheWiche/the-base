import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:the_base/features/settings/data/app_update_service.dart';
import 'package:the_base/features/settings/domain/app_update.dart';

String _release(String tag, {List<Map<String, Object?>>? assets, String body = 'Notas'}) =>
    jsonEncode({
      'tag_name': tag,
      'name': 'Release $tag',
      'body': body,
      'html_url': 'https://github.com/TheWiche/the-base/releases/tag/$tag',
      'assets': assets ??
          [
            {'name': 'the-base.sha', 'browser_download_url': 'https://x/sha'},
            {'name': 'app-release.apk', 'browser_download_url': 'https://x/app-release.apk'},
          ],
    });

void main() {
  test('compareVersions ordena numéricamente', () {
    expect(compareVersions('1.16.0', '1.15.1'), greaterThan(0));
    expect(compareVersions('v1.9.0', '1.10.0'), lessThan(0));
    expect(compareVersions('1.15.1', '1.15.1+31'), 0);
    expect(compareVersions('1.16', '1.16.0'), 0);
    expect(compareVersions('2.0.0', '1.99.99'), greaterThan(0));
    expect(compareVersions('abc', '1.0.0'), 0);
  });

  group('AppUpdateService', () {
    Object? failure;
    String body = '';
    AppUpdateService build() => AppUpdateService(
          fetcher: (url, timeout) async {
            if (failure != null) throw failure!;
            return body;
          },
        );

    setUp(() {
      failure = null;
      body = _release('v1.16.0');
    });

    test('hay actualización: ofrece el APK y las notas', () async {
      final res = await build().check('1.15.1');
      expect(res, isA<AppUpdateAvailable>());
      final release = (res as AppUpdateAvailable).release;
      expect(release.version, '1.16.0');
      expect(release.downloadUrl, 'https://x/app-release.apk');
      expect(release.notes, 'Notas');
    });

    test('misma versión o más nueva instalada: al día', () async {
      expect(await build().check('1.16.0'), isA<AppUpToDate>());
      expect(await build().check('1.17.0'), isA<AppUpToDate>());
    });

    test('sin APK usa la página del release', () async {
      body = _release('v1.16.0', assets: []);
      final res = await build().check('1.15.1') as AppUpdateAvailable;
      expect(res.release.downloadUrl, contains('/releases/tag/v1.16.0'));
    });

    test('sin red, HTTP y respuestas inválidas', () async {
      failure = const SocketException('sin red');
      expect(await build().check('1.15.1'), isA<AppUpdateOffline>());
      failure = const HttpException('HTTP 403');
      expect(await build().check('1.15.1'), isA<AppUpdateError>());
      failure = null;
      body = '[]';
      expect(await build().check('1.15.1'), isA<AppUpdateError>());
      body = jsonEncode({'tag_name': 'nightly'});
      expect(await build().check('1.15.1'), isA<AppUpdateError>());
    });
  });
}

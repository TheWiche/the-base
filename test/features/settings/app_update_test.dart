import 'dart:convert';
import 'dart:ffi' show Abi;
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

/// Names, sizes and order of the real v1.17.0 release: the universal one comes first.
final _realAssets = [
  for (final (name, size) in [
    ('the-base.apk', 71000000),
    ('TheBase_v1.17.0_arm64.apk', 26000000),
    ('TheBase_v1.17.0_armeabi-v7a.apk', 23000000),
    ('TheBase_v1.17.0_x86_64.apk', 28000000),
  ])
    {
      'name': name,
      'size': size,
      'digest': 'sha256:abc$size',
      'browser_download_url': 'https://x/$name',
    },
];

void main() {
  group('the APK made for this phone', () {
    String? pick(Abi abi, List<Map<String, Object?>> assets) =>
        AppUpdateService.parseRelease(jsonDecode(_release('v1.17.0', assets: assets)), abi)
            .apk
            ?.name;

    test('each processor gets its own, the rest the universal one', () {
      expect(pick(Abi.androidArm64, _realAssets), 'TheBase_v1.17.0_arm64.apk');
      expect(pick(Abi.androidArm, _realAssets), 'TheBase_v1.17.0_armeabi-v7a.apk');
      expect(pick(Abi.androidX64, _realAssets), 'TheBase_v1.17.0_x86_64.apk');
      expect(pick(Abi.androidIA32, _realAssets), 'the-base.apk');
    });

    test('also with the names Flutter gives them', () {
      final assets = [
        for (final n in ['app-armeabi-v7a', 'app-arm64-v8a', 'app-x86_64', 'app'])
          {'name': '$n-release.apk', 'browser_download_url': 'https://x/$n'},
      ];
      expect(pick(Abi.androidArm64, assets), 'app-arm64-v8a-release.apk');
      expect(pick(Abi.androidArm, assets), 'app-armeabi-v7a-release.apk');
      expect(pick(Abi.androidIA32, assets), 'app-release.apk');
    });

    test('without its own takes the universal, never one for another processor', () {
      expect(pick(Abi.androidArm64, [_realAssets[0], _realAssets[2]]), 'the-base.apk');
      expect(pick(Abi.androidArm64, [_realAssets[2]]), isNull);
    });

    test('keeps the size and checksum to verify the download', () {
      final apk = AppUpdateService.parseRelease(
        jsonDecode(_release('v1.17.0', assets: _realAssets)),
        Abi.androidArm64,
      ).apk!;
      expect(apk.size, 26000000);
      expect(apk.sha256, 'abc26000000');
    });
  });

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

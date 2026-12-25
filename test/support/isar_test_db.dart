import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:the_base/core/database/isar_service.dart';

/// Abre una base de datos Isar de verdad en una carpeta temporal, con la librería que
/// trae `isar_flutter_libs` para el computador donde corren las pruebas.
Future<void> openTestDatabase() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final config = jsonDecode(File('.dart_tool/package_config.json').readAsStringSync()) as Map;
  final root = (config['packages'] as List)
      .cast<Map<dynamic, dynamic>>()
      .firstWhere((p) => p['name'] == 'isar_flutter_libs')['rootUri'] as String;
  final dir = Uri.parse(root).toFilePath();
  await Isar.initializeIsarCore(
    libraries: {
      Abi.linuxX64: '$dir/linux/libisar.so',
      Abi.windowsX64: '$dir/windows/isar.dll',
      Abi.macosArm64: '$dir/macos/libisar.dylib',
      Abi.macosX64: '$dir/macos/libisar.dylib',
    },
  );
  final temp = Directory.systemTemp.createTempSync('the_base_test');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (_) async => temp.path,
  );
  await IsarService.initializeForTest();
}

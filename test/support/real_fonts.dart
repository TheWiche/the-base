import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

/// Carga las fuentes reales (Nunito, SpaceMono y los íconos) para que las
/// pruebas midan y dibujen como en el teléfono, no con la fuente de relleno.
Future<void> loadRealFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final path in files) {
      loader.addFont(File(path).readAsBytes().then(ByteData.sublistView));
    }
    await loader.load();
  }

  final config = jsonDecode(File('.dart_tool/package_config.json').readAsStringSync()) as Map;
  final lucide = (config['packages'] as List)
      .cast<Map<dynamic, dynamic>>()
      .firstWhere((p) => p['name'] == 'lucide_icons_flutter')['rootUri'] as String;
  final lucideDir = Uri.parse(lucide).toFilePath();

  await load('Nunito', ['assets/fonts/Nunito-Variable.ttf']);
  await load('SpaceMono', [
    'assets/fonts/SpaceMono-Regular.ttf',
    'assets/fonts/SpaceMono-Bold.ttf',
  ]);
  await load('packages/lucide_icons_flutter/Lucide', ['$lucideDir/assets/lucide.ttf']);
}

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_base/core/theme/app_theme.dart';
import 'package:the_base/core/widgets/pwa_prompts.dart';
import 'package:the_base/features/orders/presentation/widgets/table_order_sheets.dart';

import '../support/real_fonts.dart';

/// Genera imágenes de los diálogos para revisarlos sin emulador:
/// `SHOTS_DIR=carpeta flutter test test/shots`.
final _dir = Platform.environment['SHOTS_DIR'];

Future<void> _shot(WidgetTester tester, String name, void Function(BuildContext) open) async {
  tester.view.physicalSize = const Size(390, 520);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => open(context),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  await tester.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_dir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(loadRealFonts);

  testWidgets('nombre nuevo', skip: _dir == null, (tester) async {
    await _shot(
      tester,
      'nombre',
      (c) => showPwaNamePrompt(context: c, title: 'Nueva categoría'),
    );
  });

  testWidgets('apodo de mesa', skip: _dir == null, (tester) async {
    await _shot(
      tester,
      'apodo',
      (c) => showDialog<void>(
        context: c,
        builder: (_) => const Dialog(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: OrderRenameApodoContent(initial: 'Juan', hasApodo: true),
          ),
        ),
      ),
    );
  });

  testWidgets('confirmar borrado', skip: _dir == null, (tester) async {
    await _shot(
      tester,
      'borrar',
      (c) => showPwaConfirm(
        context: c,
        title: '¿Eliminar producto?',
        message: 'Se quitará del menú.',
      ),
    );
  });
}

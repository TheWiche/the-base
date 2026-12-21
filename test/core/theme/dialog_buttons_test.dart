import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_base/core/theme/app_theme.dart';
import 'package:the_base/core/widgets/pwa_prompts.dart';
import 'package:the_base/core/widgets/pwa_text_field.dart';
import 'package:the_base/features/orders/presentation/widgets/table_order_sheets.dart';

import '../../support/real_fonts.dart';

/// Los diálogos se prueban con el tema REAL de la app: el tema por defecto de
/// Flutter no reproduce cómo quedan los botones en el teléfono.
Future<void> _open(WidgetTester tester, Widget content) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: Center(child: SizedBox(width: 320, child: content))),
    ),
  );
}

void main() {
  setUpAll(loadRealFonts);

  testWidgets('el botón Guardar del apodo se ve y cabe en el diálogo', (tester) async {
    await _open(tester, const OrderRenameApodoContent(initial: 'Juan', hasApodo: true));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(FilledButton)).width, lessThan(160));
  });

  testWidgets('el botón de confirmar del nombre se ve y cabe', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showPwaNamePrompt(context: context, title: 'Nueva categoría'),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(FilledButton)).width, lessThan(200));
  });

  testWidgets('el texto del campo queda centrado y a 14 px del borde', (tester) async {
    final controller = TextEditingController(text: 'Juan');
    addTearDown(controller.dispose);
    await _open(tester, PwaTextField(controller: controller, hint: 'Nombre'));
    final box = tester.getRect(find.byType(PwaTextField));
    final text = tester.getRect(find.byType(EditableText));
    expect(text.left - box.left, closeTo(15, 1));
    expect(text.center.dy, closeTo(box.center.dy, 1.5));
  });
}

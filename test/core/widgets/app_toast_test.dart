import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import 'package:the_base/core/widgets/app_toast.dart';

Future<BuildContext> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late BuildContext ctx;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (c) {
            ctx = c;
            return const SizedBox.expand();
          },
        ),
      ),
    ),
  );
  return ctx;
}

void main() {
  testWidgets('toast sits 80 px above the bottom edge, centered', (tester) async {
    final ctx = await _pump(tester);
    AppToast.success(ctx, 'Listo');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    final rect = tester.getRect(find.byType(Material).last);
    expect(rect.bottom, closeTo(1600 - 80, 1));
    expect(rect.center.dx, closeTo(400, 1));
    expect(rect.top, greaterThan(800));

    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Listo'), findsNothing);
  });

  testWidgets('a new toast replaces the previous one', (tester) async {
    final ctx = await _pump(tester);
    AppToast.success(ctx, 'Primero');
    await tester.pump(const Duration(milliseconds: 300));
    AppToast.error(ctx, 'Segundo');
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Primero'), findsNothing);
    expect(find.text('Segundo'), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('X closes the toast and the action runs once', (tester) async {
    final ctx = await _pump(tester);
    var calls = 0;
    AppToast.success(ctx, 'Hecho', actionLabel: 'Deshacer', onAction: () => calls++);
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('DESHACER'));
    await tester.pump();
    expect(calls, 1);
    expect(find.text('Hecho'), findsNothing);

    AppToast.info(ctx, 'Otro');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byIcon(LucideIcons.x));
    await tester.pump();
    expect(find.text('Otro'), findsNothing);
  });
}

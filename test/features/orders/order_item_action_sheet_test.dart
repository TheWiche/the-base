import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_base/features/orders/domain/entities/order_item_entity.dart';
import 'package:the_base/features/orders/presentation/widgets/table_order_sheets.dart';
import 'package:the_base/features/tables/domain/entities/table_session_entity.dart';

OrderItemEntity _item({
  OrderItemStatus status = OrderItemStatus.pending,
  bool isPaid = false,
  String? note,
  bool? toBar,
}) =>
    OrderItemEntity(
      id: 1,
      tableSessionId: 1,
      productName: 'Cerveza',
      price: 5000,
      quantity: 2,
      category: ProductCategory.standard,
      orderedAt: DateTime(2026, 1, 1, 20),
      status: status,
      isPaid: isPaid,
      note: note,
      toBar: toBar,
    );

TableSessionEntity _table(int id) => TableSessionEntity(
      id: id,
      tableNumber: id,
      status: TableStatus.open,
      openedAt: DateTime(2026, 1, 1, 19),
    );

Future<void> _pump(
  WidgetTester tester,
  OrderItemEntity item, {
  List<TableSessionEntity> tables = const [],
  void Function(int, bool?)? onQuantity,
  void Function(String)? onNote,
  void Function(TableSessionEntity)? onMove,
  void Function(bool?)? onRepeat,
  void Function(bool)? onToBar,
  bool linkedToBar = false,
}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: OrderItemActionSheet(
          item: item,
          otherTables: tables,
          onQuantity: onQuantity ?? (_, __) {},
          onNote: onNote ?? (_) {},
          onMove: onMove ?? (_) {},
          onRepeat: onRepeat ?? (_) {},
          linkedToBar: linkedToBar,
          onToBar: onToBar,
          onCancel: () {},
          onDelete: () {},
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('stepper saves the new quantity and warns when a delivered line grows',
      (tester) async {
    int? saved;
    await _pump(tester, _item(status: OrderItemStatus.delivered), onQuantity: (q, _) => saved = q);

    expect(find.text('Guardar cantidad (3)'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Agregar uno'));
    await tester.pump();
    expect(find.text('Las unidades nuevas quedan pendientes en Pedidos.'), findsOneWidget);

    await tester.tap(find.text('Guardar cantidad (3)'));
    expect(saved, 3);
  });

  testWidgets('cannot go below one unit', (tester) async {
    await _pump(tester, _item());
    await tester.tap(find.bySemanticsLabel('Quitar uno'));
    await tester.pump();
    expect(find.text('Guardar cantidad (1)'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Quitar uno'));
    await tester.pump();
    expect(find.text('Guardar cantidad (1)'), findsOneWidget);
  });

  testWidgets('note view saves the typed note', (tester) async {
    String? saved;
    await _pump(tester, _item(), onNote: (n) => saved = n);

    await tester.tap(find.text('Agregar nota'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'sin hielo');
    await tester.tap(find.text('Guardar nota'));
    expect(saved, 'sin hielo');
  });

  testWidgets('move lists the other open tables and picks one', (tester) async {
    TableSessionEntity? moved;
    await _pump(tester, _item(), tables: [_table(2), _table(3)], onMove: (t) => moved = t);

    await tester.tap(find.text('Mover a otra mesa'));
    await tester.pump();
    expect(find.text('Mesa 2'), findsOneWidget);
    await tester.tap(find.text('Mesa 3'));
    expect(moved?.id, 3);
  });

  testWidgets('move is disabled with no other open table', (tester) async {
    await _pump(tester, _item());
    expect(find.text('No hay otra mesa abierta'), findsOneWidget);
  });

  testWidgets('paid and cancelled items cannot be edited', (tester) async {
    await _pump(tester, _item(isPaid: true));
    expect(find.text('Cantidad'), findsNothing);
    expect(find.text('Cancelar ítem'), findsNothing);
    expect(find.text('Repetir'), findsOneWidget);
  });

  group('linked to a bar screen', () {
    testWidgets('extra units ask whether the bar has to prepare them', (tester) async {
      final saved = <(int, bool?)>[];
      await _pump(
        tester,
        _item(toBar: true),
        linkedToBar: true,
        onQuantity: (q, toBar) => saved.add((q, toBar)),
      );
      await tester.tap(find.bySemanticsLabel('Agregar uno'));
      await tester.pump();
      expect(find.text('Guardar cantidad (3)'), findsNothing);
      await tester.tap(find.text('Enviar 1 más a la barra'));
      await tester.tap(find.text('Solo anotar, sin pedirlo a la barra'));
      expect(saved, [(3, true), (3, false)]);
    });

    testWidgets('a line can be sent, withdrawn and repeated either way', (tester) async {
      final toBar = <bool>[];
      final repeated = <bool?>[];
      Future<void> pump(bool? sent) => _pump(
            tester,
            _item(toBar: sent),
            linkedToBar: true,
            onToBar: toBar.add,
            onRepeat: repeated.add,
          );
      await pump(false);
      await tester.tap(find.text('Enviar a la barra'));
      await pump(true);
      await tester.tap(find.text('Quitar de la barra (solo anotar)'));
      expect(toBar, [true, false]);

      await tester.tap(find.text('Repetir y enviar a la barra'));
      await tester.tap(find.text('Repetir, solo anotar'));
      expect(repeated, [true, false]);
    });
  });
}

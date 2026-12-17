import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:the_base/core/theme/app_colors.dart';
import 'package:the_base/features/orders/domain/entities/order_item_entity.dart';
import 'package:the_base/features/orders/presentation/widgets/receipt_view.dart';

OrderItemEntity _item(
  int id, {
  required String name,
  required OrderItemStatus status,
  bool paid = false,
  String? note,
  int price = 8000,
  int quantity = 1,
}) =>
    OrderItemEntity(
      id: id,
      tableSessionId: 1,
      productName: name,
      price: price,
      quantity: quantity,
      category: ProductCategory.values.first,
      orderedAt: DateTime(2026, 1, 1, 20, 15),
      status: status,
      isPaid: paid,
      note: note,
      menuCategory: 'Cervezas',
    );

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

void main() {
  setUpAll(() => initializeDateFormatting('es_CO'));

  testWidgets('chronological lines use filled status dots and indent notes', (tester) async {
    await _pump(
      tester,
      ReceiptChronological(
        items: [
          _item(1, name: 'Aguila', status: OrderItemStatus.pending, note: 'Bien fría'),
          _item(2, name: 'Poker', status: OrderItemStatus.delivered, paid: true),
          _item(3, name: 'Club', status: OrderItemStatus.delivered),
        ],
      ),
    );

    final dots = tester
        .widgetList<Container>(find.byType(Container))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .where((d) => d.shape == BoxShape.circle)
        .map((d) => d.color)
        .toList();
    expect(dots, [AppColors.statusOrange, AppColors.secondary, AppColors.statusBlue]);

    final noteLeft = tester.getTopLeft(find.text('↳ Bien fría')).dx;
    final nameLeft = tester.getTopLeft(find.text('1× Aguila')).dx;
    expect(noteLeft, closeTo(nameLeft, 0.5));
  });

  testWidgets('footer shows total, paid and saldo without letter spacing', (tester) async {
    await _pump(
      tester,
      ReceiptFooter(
        items: [
          _item(1, name: 'Aguila', status: OrderItemStatus.delivered, paid: true),
          _item(2, name: 'Poker', status: OrderItemStatus.delivered),
        ],
        showThanks: true,
      ),
    );

    expect(find.text('TOTAL'), findsOneWidget);
    expect(find.text('\$ 16.000'), findsOneWidget);
    expect(find.text('pagado'), findsOneWidget);
    expect(find.text('-\$ 8.000'), findsOneWidget);
    expect(find.text('SALDO'), findsOneWidget);
    expect(find.text('¡gracias por venir!'), findsOneWidget);
    expect(tester.widget<Text>(find.text('TOTAL')).style?.letterSpacing, 0);
  });

  testWidgets('grouped view shows category header with count and c/u line', (tester) async {
    await _pump(
      tester,
      ReceiptGrouped(
        items: [
          _item(1, name: 'Aguila', status: OrderItemStatus.delivered),
          _item(2, name: 'Aguila', status: OrderItemStatus.delivered),
        ],
      ),
    );

    expect(find.text('CERVEZAS (2)'), findsOneWidget);
    expect(find.text('2× Aguila'), findsOneWidget);
    expect(find.text('\$ 8.000 c/u'), findsOneWidget);
  });
}

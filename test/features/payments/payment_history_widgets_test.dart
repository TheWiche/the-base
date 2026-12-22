import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_base/features/orders/domain/entities/order_item_entity.dart';
import 'package:the_base/features/payments/domain/entities/payment_receipt_entity.dart';
import 'package:the_base/features/payments/domain/payment_history.dart';
import 'package:the_base/features/payments/presentation/widgets/billing_bottom_bar.dart';
import 'package:the_base/features/tables/presentation/widgets/payment_history_view.dart';

Widget _wrap(Widget child) =>
    MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child)));

void main() {
  testWidgets('PaymentHistoryView shows each payment, what is owed and the total', (tester) async {
    final history = buildPaymentHistory(
      [
        OrderItemEntity(
          id: 1,
          tableSessionId: 1,
          productName: 'Aguila',
          price: 5000,
          quantity: 2,
          category: ProductCategory.standard,
          orderedAt: DateTime(2026, 1, 1, 20),
          status: OrderItemStatus.delivered,
          isPaid: true,
          paymentReceiptId: 1,
        ),
        OrderItemEntity(
          id: 2,
          tableSessionId: 1,
          productName: 'Papas',
          price: 3000,
          quantity: 1,
          category: ProductCategory.standard,
          orderedAt: DateTime(2026, 1, 1, 20),
          status: OrderItemStatus.pending,
          isPaid: false,
        ),
      ],
      [
        PaymentReceiptEntity(
          id: 1,
          tableSessionId: 1,
          amountPaid: 20000,
          changeGiven: 10000,
          tipAmount: 0,
          paymentMethod: PaymentMethod.cash,
          isLegalizedInCaja: true,
          paidAt: DateTime(2026, 1, 1, 21, 5),
          note: 'Ana',
        ),
      ],
      const [],
    );

    await tester.pumpWidget(_wrap(PaymentHistoryView(history: history)));

    expect(find.text('Efectivo · Ana'), findsOneWidget);
    expect(find.text('21:05'), findsOneWidget);
    expect(find.text('2× Aguila'), findsOneWidget);
    expect(find.text('Recibido \$ 20.000 · Vuelto \$ 10.000'), findsOneWidget);
    expect(find.text('FALTA POR PAGAR'), findsOneWidget);
    expect(find.text('1× Papas'), findsOneWidget);
    expect(find.text('Total pagado'), findsOneWidget);
  });

  testWidgets('PaymentHistoryView invites to charge when there are no payments', (tester) async {
    await tester.pumpWidget(
      _wrap(PaymentHistoryView(history: buildPaymentHistory(const [], const [], const []))),
    );

    expect(find.text('Aún no hay pagos en esta mesa.'), findsOneWidget);
  });

  testWidgets('the method sheet hands over the typed payer name', (tester) async {
    PaymentMethod? method;
    String? payer;
    String? exactPayer;
    int? tip;
    int? exactTip;
    await tester.pumpWidget(
      _wrap(
        BillingPaymentMethodContent(
          amount: 15000,
          selectedCount: 1,
          hasUnpaid: true,
          onPickMethod: (m, name, t) {
            method = m;
            payer = name;
            tip = t;
          },
          onExactCash: (name, t) {
            exactPayer = name;
            exactTip = t;
          },
        ),
      ),
    );

    await tester.enterText(find.byType(TextField).first, '  Luis ');
    await tester.enterText(find.byType(TextField).last, '2500');
    await tester.tap(find.text('TRANSFERENCIA'));
    expect(method, PaymentMethod.transfer);
    expect(payer, 'Luis');
    expect(tip, 2500);

    await tester.tap(find.text('PAGO EXACTO'));
    expect(exactPayer, 'Luis');
    expect(exactTip, 2500);
  });

  testWidgets('payer and tip are optional', (tester) async {
    String? payer;
    int? tip;
    await tester.pumpWidget(
      _wrap(
        BillingPaymentMethodContent(
          amount: 15000,
          selectedCount: 1,
          hasUnpaid: true,
          onPickMethod: (_, name, t) {
            payer = name;
            tip = t;
          },
          onExactCash: (_, __) {},
        ),
      ),
    );

    await tester.tap(find.text('EFECTIVO'));
    expect(payer, '');
    expect(tip, 0);
  });
}

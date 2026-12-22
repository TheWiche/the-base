import 'package:flutter_test/flutter_test.dart';
import 'package:the_base/features/orders/domain/entities/order_item_entity.dart';
import 'package:the_base/features/payments/domain/entities/payment_receipt_entity.dart';
import 'package:the_base/features/payments/domain/payment_history.dart';

OrderItemEntity _item(
  int id,
  String name,
  int quantity, {
  int price = 5000,
  bool isPaid = false,
  int? receiptId,
  OrderItemStatus status = OrderItemStatus.delivered,
  String? menuCategory,
}) =>
    OrderItemEntity(
      id: id,
      tableSessionId: 1,
      productName: name,
      price: price,
      quantity: quantity,
      category: ProductCategory.standard,
      orderedAt: DateTime(2026, 1, 1, 20),
      status: status,
      isPaid: isPaid,
      paymentReceiptId: receiptId,
      menuCategory: menuCategory,
    );

PaymentReceiptEntity _payment(
  int id, {
  required int paid,
  int change = 0,
  int tip = 0,
  PaymentMethod method = PaymentMethod.cash,
  bool advance = false,
  String? note,
  int minute = 0,
}) =>
    PaymentReceiptEntity(
      id: id,
      tableSessionId: 1,
      amountPaid: paid,
      changeGiven: change,
      tipAmount: tip,
      paymentMethod: method,
      isLegalizedInCaja: true,
      paidAt: DateTime(2026, 1, 1, 21, minute),
      isGeneralAdvance: advance,
      note: note,
    );

String _money(int v) => '\$$v';
String _time(DateTime d) => '${d.hour}:${d.minute.toString().padLeft(2, '0')}';

void main() {
  const order = ["Fría's", 'Otros'];

  test('assigns the paid products to their receipt, oldest payment first', () {
    final history = buildPaymentHistory(
      [
        _item(1, 'Aguila', 2, isPaid: true, receiptId: 11),
        _item(2, 'Papas', 1, isPaid: true, receiptId: 10),
      ],
      [
        _payment(11, paid: 10000, minute: 30, note: ' Ana '),
        _payment(10, paid: 5000, minute: 5),
      ],
      order,
    );

    expect(history.entries.map((e) => e.payment.id), [10, 11]);
    expect(history.entries.last.payer, 'Ana');
    expect(history.entries.last.products.single.qty, 2);
    expect(history.entries.last.coveredTotal, 10000);
    expect(history.entries.first.payer, isNull);
    expect(history.totalPaid, 15000);
  });

  test('counts change out: net is paid minus change', () {
    final history = buildPaymentHistory(
      [_item(1, 'Aguila', 1, isPaid: true, receiptId: 1)],
      [_payment(1, paid: 20000, change: 15000)],
      order,
    );

    expect(history.entries.single.net, 5000);
    expect(history.totalPaid, 5000);
  });

  test('an advance has no products; unpaid lines are pending; cancelled lines are ignored', () {
    final history = buildPaymentHistory(
      [
        _item(1, 'Aguila', 2),
        _item(2, 'Ron', 1, status: OrderItemStatus.cancelled),
      ],
      [_payment(1, paid: 4000, advance: true)],
      order,
    );

    expect(history.entries.single.isAdvance, isTrue);
    expect(history.entries.single.products, isEmpty);
    expect(history.pending.products.single.name, 'Aguila');
    expect(history.pending.total, 10000);
  });

  test('paid lines without a known receipt show up as paid without detail', () {
    final history = buildPaymentHistory(
      [
        _item(1, 'Aguila', 1, isPaid: true),
        _item(2, 'Poker', 1, isPaid: true, receiptId: 99),
      ],
      [_payment(1, paid: 10000)],
      order,
    );

    expect(history.unassigned.products.map((p) => p.name), containsAll(['Aguila', 'Poker']));
    expect(history.unassigned.total, 10000);
  });

  test('merges identical lines and sorts by category order then name', () {
    final history = buildPaymentHistory(
      [
        _item(1, 'Papas', 1, menuCategory: 'Otros'),
        _item(2, 'Aguila', 1, menuCategory: "Fría's"),
        _item(3, 'Aguila', 2, menuCategory: "Fría's"),
      ],
      const [],
      order,
    );

    expect(history.pending.products.map((p) => p.name), ['Aguila', 'Papas']);
    expect(history.pending.products.first.qty, 3);
  });

  test('text version lists payments, pending balance and the total', () {
    final history = buildPaymentHistory(
      [
        _item(1, 'Aguila', 2, isPaid: true, receiptId: 1),
        _item(2, 'Papas', 1),
      ],
      [_payment(1, paid: 20000, change: 10000, tip: 1000, note: 'Ana', minute: 5)],
      order,
    );

    final text = paymentHistoryText(history, money: _money, time: _time);

    expect(text, contains('PAGOS DE LA MESA'));
    expect(text, contains('21:05 · Efectivo · Ana'));
    expect(text, contains('  Pagó \$10000'));
    expect(text, contains('  2x Aguila \$10000'));
    expect(text, contains('  Propina \$1000'));
    expect(text, contains('FALTA POR PAGAR \$5000'));
    expect(text, contains('TOTAL PAGADO \$10000'));
  });

  test('text version of a table with no payments says so', () {
    final text = paymentHistoryText(
      buildPaymentHistory(const [], const [], order),
      money: _money,
      time: _time,
    );

    expect(text, contains('Sin pagos registrados.'));
  });
}

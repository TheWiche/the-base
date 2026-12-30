import 'package:flutter_test/flutter_test.dart';
import 'package:the_base/features/bar_link/domain/bar_link.dart';
import 'package:the_base/features/bar_link/domain/sold_out.dart';

void main() {
  test('bar codes are read however the waiter types them', () {
    expect(parseBarCode('k7qm 4xpa'), 'K7QM4XPA');
    expect(parseBarCode(' K7QM-4XPA '), 'K7QM4XPA');
    expect(parseBarCode('K7QM-4XP'), isNull);
    expect(parseBarCode('K7QM-4XP0'), isNull); // 0, O, 1, I and L are never used
  });

  test('invitations are read alone, as a link or inside the whole message', () {
    const url = 'https://the-base-pwa.pages.dev/unirse';
    for (final text in [
      '$url#K7QM-4XPA',
      '$url?c=K7QM4XPA',
      '$url?sinapp=1#K7QM-4XPA',
      'Conéctate a la pantalla de la barra en The Base:\n$url#K7QM-4XPA',
      'k7qm 4xpa',
    ]) {
      expect(readBarInvite(text), 'K7QM4XPA', reason: text);
    }
    for (final text in ['', 'hola', url, '$url#K7QM', '$url?c=']) {
      expect(readBarInvite(text), isNull, reason: text);
    }
  });

  test('messages from the server are checked before being used', () {
    final status = BarStatus.tryParse({
      't': 'status',
      'seq': 3,
      'ready': [1, 2],
      'screens': 1,
      'out': [4],
      'soldOut': ['Poker'],
      'calledAt': 99,
      'access': 'waiting',
      'tables': 7,
      'menu': 12,
    })!;
    expect(status.ready, [1, 2]);
    expect(status.out, [4]);
    expect(status.soldOut, ['Poker']);
    expect(status.calledAt, 99);
    expect(status.waiting, isTrue);
    expect(status.tables, 7);
    expect(status.menu, 12);
    // An older server only sends the first four.
    final old = BarStatus.tryParse({'t': 'status', 'seq': 0, 'ready': <int>[], 'screens': 0})!;
    expect(old.soldOut, isEmpty);
    expect(old.calledAt, isNull);
    expect(old.waiting, isFalse);
    expect(old.tables, isNull);
    expect(BarStatus.tryParse({'t': 'board'}), isNull);
    expect(BarStatus.tryParse('pong'), isNull);
  });

  test('a saved line survives being written and read', () {
    const line = WireLine(
      key: 7,
      table: 3,
      product: 'Águila',
      quantity: 2,
      price: 6000,
      note: null,
      orderedAt: 1000,
      state: BarLineState.paid,
    );
    expect(WireLine.tryParse(line.toJson()), line);
    expect(WireLine.tryParse({'key': 7}), isNull);
    // Saved by v1.18, before prices were sent.
    final old = WireLine.tryParse(line.toJson()..remove('price'));
    expect(old?.product, 'Águila');
    expect(old?.price, isNull);
  });

  group('sold out', () {
    test('composed names are short and use the base', () {
      expect(composedName('Michelada de Cerveza', 'Cerveza Poker'), 'M. Cerveza · Poker');
      expect(baseLabel('Soda Hatsu Sola'), 'Hatsu');
    });

    test('running out of a base also blocks what is made with it', () {
      expect(isSoldOut('Cerveza Poker', ['cerveza poker ']), isTrue);
      expect(isSoldOut('M. Cerveza · Poker', ['Cerveza Poker']), isTrue);
      expect(isSoldOut('M. Cerveza · Águila', ['Cerveza Poker']), isFalse);
      expect(isSoldOut('M. Cerveza · Águila', ['Michelada de Cerveza']), isTrue);
      expect(isSoldOut('Cerveza Poker', ['M. Cerveza · Poker']), isFalse);
      expect(isSoldOut('Poker', []), isFalse);
    });
  });
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_base/features/orders/presentation/providers/order_providers.dart';
import 'package:the_base/features/tips/data/tip_repository.dart';
import 'package:the_base/features/tips/domain/tip_entity.dart';
import 'package:the_base/features/tips/presentation/providers/tip_providers.dart';
import 'package:the_base/features/tips/presentation/widgets/tips_card.dart';
import 'package:the_base/features/tips/presentation/widgets/tips_sheet.dart';

/// In-memory stand-in for the Isar-backed repository.
class _FakeTipRepository extends TipRepository {
  _FakeTipRepository();

  final _tips = <TipEntity>[];
  final _controller = StreamController<List<TipEntity>>.broadcast();
  int _nextId = 1;

  void _emit() => _controller.add(List.of(_tips.reversed));

  @override
  Stream<List<TipEntity>> watchTips() async* {
    yield List.of(_tips.reversed);
    yield* _controller.stream;
  }

  @override
  Future<void> addTip({required int amount, int? tableSessionId}) async {
    _tips.add(
      TipEntity(
        id: _nextId++,
        amount: amount,
        createdAt: DateTime(2026, 1, 1, 20, 30),
        tableSessionId: tableSessionId,
      ),
    );
    _emit();
  }

  @override
  Future<void> deleteTip(int id) async {
    _tips.removeWhere((t) => t.id == id);
    _emit();
  }
}

Widget _app(_FakeTipRepository repo, Widget child) => ProviderScope(
      overrides: [
        tipRepositoryProvider.overrideWithValue(repo),
        activeSessionsProvider.overrideWith((ref) => Stream.value(const [])),
      ],
      child: MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child))),
    );

void main() {
  test('sumTips adds every tip', () {
    final tips = [
      TipEntity(id: 1, amount: 1000, createdAt: DateTime(2026)),
      TipEntity(id: 2, amount: 2500, createdAt: DateTime(2026)),
    ];
    expect(sumTips(tips), 3500);
    expect(sumTips(const []), 0);
  });

  testWidgets('the card starts at zero and counts the notes', (tester) async {
    final repo = _FakeTipRepository();
    await tester.pumpWidget(_app(repo, const TipsCard()));
    await tester.pump();

    expect(find.text('PROPINAS DEL TURNO'), findsOneWidget);
    expect(find.textContaining('registro'), findsNothing);

    await repo.addTip(amount: 2000);
    await repo.addTip(amount: 5000);
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('\$ 7.000'), findsOneWidget);
    expect(find.textContaining('2 registros'), findsOneWidget);
  });

  testWidgets('the sheet adds a quick tip and a custom one, and deletes one', (tester) async {
    final repo = _FakeTipRepository();
    await tester.pumpWidget(_app(repo, const TipsSheet()));
    await tester.pump();

    await tester.tap(find.text('+2.000'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Total \$ 2.000'), findsOneWidget);

    await tester.tap(find.text('Otro valor'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '7500');
    await tester.pump();
    await tester.tap(find.text('Guardar'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Total \$ 9.500'), findsOneWidget);

    await tester.tap(find.byTooltip('Eliminar propina').first);
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Total \$ 2.000'), findsOneWidget);
  });

  testWidgets('the custom save button does nothing until there is a value', (tester) async {
    final repo = _FakeTipRepository();
    await tester.pumpWidget(_app(repo, const TipsSheet()));
    await tester.pump();

    await tester.tap(find.text('Otro valor'));
    await tester.pump();
    await tester.tap(find.text('Guardar'));
    await tester.pump();

    expect(find.textContaining('Total \$ 0'), findsOneWidget);
  });
}

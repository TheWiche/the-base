import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_base/core/errors/result.dart';
import 'package:the_base/core/theme/theme_provider.dart';
import 'package:the_base/features/orders/domain/entities/order_item_entity.dart';
import 'package:the_base/features/orders/domain/repositories/i_order_repository.dart';
import 'package:the_base/features/orders/domain/usecases/watch_table_orders_usecase.dart';
import 'package:the_base/features/orders/presentation/providers/order_providers.dart';
import 'package:the_base/features/payments/domain/entities/payment_receipt_entity.dart';
import 'package:the_base/features/payments/presentation/providers/payment_providers.dart';
import 'package:the_base/features/tables/domain/entities/table_session_entity.dart';
import 'package:the_base/features/tables/presentation/screens/table_history_detail_screen.dart';
import 'package:the_base/features/tables/presentation/screens/table_history_screen.dart';

class _FakeOrderRepository implements IOrderRepository {
  _FakeOrderRepository(this.sessions, this.items);

  final List<TableSessionEntity> sessions;
  final Map<int, List<OrderItemEntity>> items;
  final reopened = <int>[];

  @override
  Future<Result<List<TableSessionEntity>>> getClosedSessions() async => Ok(sessions);

  @override
  Future<Result<TableSessionEntity>> getSession(int sessionId) async =>
      Ok(sessions.firstWhere((s) => s.id == sessionId));

  @override
  Stream<List<OrderItemEntity>> watchTableItems(int sessionId) =>
      Stream.value(items[sessionId] ?? const []);

  @override
  Future<Result<TableSessionEntity>> reactivateSession(int sessionId) async {
    reopened.add(sessionId);
    return Ok(sessions.firstWhere((s) => s.id == sessionId));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _t0 = DateTime(2026, 5, 4, 19, 0);

TableSessionEntity _session(int id, int number, {String? apodo, String? code}) =>
    TableSessionEntity(
      id: id,
      tableNumber: number,
      status: TableStatus.closed,
      openedAt: _t0,
      closedAt: _t0.add(const Duration(hours: 2)),
      apodo: apodo,
      verificationCode: code,
    );

OrderItemEntity _item(
  int id,
  int sessionId,
  String name, {
  int price = 8000,
  int quantity = 1,
  OrderItemStatus status = OrderItemStatus.delivered,
  String category = 'Cervezas',
}) =>
    OrderItemEntity(
      id: id,
      tableSessionId: sessionId,
      productName: name,
      price: price,
      quantity: quantity,
      category: ProductCategory.standard,
      orderedAt: _t0.add(Duration(minutes: id)),
      status: status,
      isPaid: true,
      menuCategory: category,
    );

PaymentReceiptEntity _payment(int sessionId, int amount, {int tip = 0}) => PaymentReceiptEntity(
      id: 1,
      tableSessionId: sessionId,
      amountPaid: amount,
      changeGiven: 0,
      tipAmount: tip,
      paymentMethod: PaymentMethod.cash,
      isLegalizedInCaja: true,
      paidAt: _t0.add(const Duration(hours: 1, minutes: 30)),
    );

Future<_FakeOrderRepository> _pump(
  WidgetTester tester, {
  required String initial,
  required List<TableSessionEntity> sessions,
  required Map<int, List<OrderItemEntity>> items,
  Map<int, List<PaymentReceiptEntity>> payments = const {},
}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'thebase_bar_name': 'EL RINCON'});
  final prefs = await SharedPreferences.getInstance();
  final repo = _FakeOrderRepository(sessions, items);

  final router = GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(path: '/tables', builder: (_, __) => const Scaffold(body: Text('TABLES'))),
      GoRoute(
        path: '/tables/historial',
        builder: (_, __) => const TableHistoryScreen(),
        routes: [
          GoRoute(
            path: ':sessionId',
            builder: (_, state) =>
                TableHistoryDetailScreen(sessionId: int.parse(state.pathParameters['sessionId']!)),
          ),
        ],
      ),
    ],
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        orderRepositoryProvider.overrideWithValue(repo),
        watchTableOrdersUseCaseProvider.overrideWithValue(WatchTableOrdersUseCase(repo)),
        sessionPaymentsProvider.overrideWith((ref, id) => Stream.value(payments[id] ?? const [])),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _drainToast(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

void main() {
  final sessions = [
    _session(1, 3, apodo: 'Los Pibes', code: 'AB12'),
    _session(2, 5),
  ];
  final items = {
    1: [
      _item(1, 1, 'Aguila', quantity: 2),
      _item(2, 1, 'Poker'),
      _item(3, 1, 'Club', status: OrderItemStatus.cancelled),
    ],
    2: [_item(4, 2, 'Pola', price: 5000)],
  };

  group('TableHistoryScreen', () {
    testWidgets('lists closed tables with totals, items and invoice code', (tester) async {
      await _pump(tester, initial: '/tables/historial', sessions: sessions, items: items);

      expect(find.text('Historial de Mesas'), findsOneWidget);
      expect(find.text('2 mesas cerradas'), findsOneWidget);
      expect(find.text('Los Pibes'), findsOneWidget);
      expect(find.text('MESA 3'), findsOneWidget);
      expect(find.text('MESA 5'), findsOneWidget);
      expect(find.text('CERRADA'), findsNWidgets(2));
      expect(find.text('\$ 24.000'), findsOneWidget);
      expect(find.text('· 3 ítems'), findsOneWidget);
      expect(find.text('\$ 5.000'), findsOneWidget);
      expect(find.text('· 1 ítem'), findsOneWidget);
      expect(find.text('#AB12'), findsOneWidget);
      expect(find.textContaining('04 may 2026 · 19:00 → 21:00'), findsNWidgets(2));
    });

    testWidgets('search filters by nickname, table and code', (tester) async {
      await _pump(tester, initial: '/tables/historial', sessions: sessions, items: items);

      await tester.enterText(find.byType(TextField), 'pibes');
      await tester.pump();
      expect(find.text('Los Pibes'), findsOneWidget);
      expect(find.text('MESA 5'), findsNothing);

      await tester.enterText(find.byType(TextField), 'mesa 5');
      await tester.pump();
      expect(find.text('MESA 5'), findsOneWidget);
      expect(find.text('Los Pibes'), findsNothing);

      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pump();
      expect(find.text('Sin coincidencias para tu búsqueda'), findsOneWidget);
    });

    testWidgets('empty history shows the invitation card and no search', (tester) async {
      await _pump(tester, initial: '/tables/historial', sessions: const [], items: const {});

      expect(find.text('0 mesas cerradas'), findsOneWidget);
      expect(find.text('No hay mesas cerradas aún'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('tapping a card opens the detail', (tester) async {
      await _pump(tester, initial: '/tables/historial', sessions: sessions, items: items);

      await tester.tap(find.text('Los Pibes'));
      await tester.pumpAndSettle();

      expect(find.text('Mesa 3 · Cerrada'), findsOneWidget);
    });
  });

  group('TableHistoryDetailScreen', () {
    Future<_FakeOrderRepository> pumpDetail(WidgetTester tester) => _pump(
          tester,
          initial: '/tables/historial/1',
          sessions: sessions,
          items: items,
          payments: {
            1: [_payment(1, 25000, tip: 1000)],
          },
        );

    testWidgets('grouped mode shows consumption, cancelled, payments and total', (tester) async {
      await pumpDetail(tester);

      expect(find.text('Los Pibes'), findsOneWidget);
      expect(find.text('EL RINCON'), findsOneWidget);
      expect(find.text('MESA 3 · "Los Pibes"'), findsOneWidget);
      expect(find.text('FACTURA #AB12'), findsOneWidget);
      expect(find.text('CONSUMO AGRUPADO'), findsOneWidget);
      expect(find.text('2x Aguila'), findsOneWidget);
      expect(find.text('\$ 16.000'), findsOneWidget);
      expect(find.text('CANCELADOS (1)'), findsOneWidget);
      expect(find.text('1x Club'), findsOneWidget);
      expect(find.text('TOTAL CUENTA'), findsOneWidget);
      expect(find.text('\$ 24.000'), findsOneWidget);
      expect(find.text('20:30 · Efectivo'), findsOneWidget);
      expect(find.text('+ Propina incluida: \$ 1.000'), findsOneWidget);
      expect(find.text('Total Pagado'), findsOneWidget);
      expect(find.text('CUENTA CERRADA Y LIQUIDADA'), findsOneWidget);
    });

    testWidgets('chronological mode lists opening, items, cancellation, payment, close',
        (tester) async {
      await pumpDetail(tester);

      await tester.tap(find.text('Cronológico'));
      await tester.pumpAndSettle();

      expect(find.text('BITÁCORA CRONOLÓGICA'), findsOneWidget);
      expect(find.text('Mesa abierta'), findsOneWidget);
      expect(find.text('+2x Aguila'), findsOneWidget);
      expect(find.text('Cancelado: 1x Club'), findsOneWidget);
      expect(find.text('Pago Efectivo'), findsOneWidget);
      expect(find.text('Cuenta cerrada y liquidada'), findsOneWidget);
      expect(find.text('CONSUMO AGRUPADO'), findsNothing);
    });

    testWidgets('Pagos mode lists each payment with its tip and the total paid', (tester) async {
      await pumpDetail(tester);

      expect(find.text('Pagos (1)'), findsOneWidget);
      await tester.tap(find.text('Pagos (1)'));
      await tester.pumpAndSettle();

      expect(find.text('Efectivo'), findsOneWidget);
      expect(find.text('Propina \$ 1.000'), findsOneWidget);
      expect(find.text('Total pagado'), findsOneWidget);
      expect(find.text('CONSUMO AGRUPADO'), findsNothing);
    });

    testWidgets('reopen asks for confirmation, reopens and goes to tables', (tester) async {
      final repo = await pumpDetail(tester);

      await tester.tap(find.text('Reabrir mesa (error de cobro)'));
      await tester.pumpAndSettle();
      expect(find.text('¿Reabrir Mesa 3?'), findsOneWidget);

      await tester.tap(find.text('Reabrir mesa'));
      await tester.pumpAndSettle();

      expect(repo.reopened, [1]);
      expect(find.text('TABLES'), findsOneWidget);
      expect(find.text('Mesa 3 reabierta'), findsOneWidget);
      await _drainToast(tester);
    });

    testWidgets('cancelling the reopen dialog changes nothing', (tester) async {
      final repo = await pumpDetail(tester);

      await tester.tap(find.byTooltip('Reabrir mesa (error de cobro)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(repo.reopened, isEmpty);
      expect(find.text('¿Reabrir Mesa 3?'), findsNothing);
    });
  });
}

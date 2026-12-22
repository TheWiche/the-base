import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_base/core/errors/failures.dart';
import 'package:the_base/core/theme/theme_provider.dart';
import 'package:the_base/features/orders/domain/entities/order_item_entity.dart';
import 'package:the_base/features/orders/domain/entities/pending_radar_item.dart';
import 'package:the_base/features/orders/presentation/providers/order_providers.dart';
import 'package:the_base/features/radar/presentation/providers/radar_providers.dart';
import 'package:the_base/features/radar/presentation/screens/radar_screen.dart';

void main() {
  final now = DateTime.now();
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  OrderItemEntity makeItem({
    required int id,
    required int sessionId,
    required String name,
    required int quantity,
    String? note,
    DateTime? orderedAt,
  }) {
    return OrderItemEntity(
      id: id,
      tableSessionId: sessionId,
      productName: name,
      price: 10000,
      quantity: quantity,
      category: ProductCategory.standard,
      orderedAt: orderedAt ?? now,
      status: OrderItemStatus.pending,
      isPaid: false,
      note: note,
    );
  }

  Widget app(List<PendingRadarItem> items, List<Override> extra) => ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          radarClockProvider.overrideWith((ref) => Stream.value(now)),
          pendingRadarItemsProvider.overrideWith((ref) => Stream.value(items)),
          pendingRadarCountProvider.overrideWith((ref) => items.length),
          ...extra,
        ],
        child: const MaterialApp(home: RadarScreen()),
      );

  testWidgets('shows Por Mesas by default, then Barra grouped by category, no chronological mode',
      (tester) async {
    final pendingItems = [
      PendingRadarItem(
        item: makeItem(id: 1, sessionId: 10, name: 'Michelada Póker', quantity: 2),
        tableNumber: 1,
      ),
      PendingRadarItem(
        item: makeItem(id: 2, sessionId: 20, name: 'Michelada Póker', quantity: 2),
        tableNumber: 3,
        tableApodo: 'Terraza',
      ),
    ];

    await tester.pumpWidget(app(pendingItems, []));
    await tester.pumpAndSettle();

    expect(find.text('Por Mesas'), findsOneWidget);
    expect(find.text('Barra'), findsOneWidget);
    expect(find.text('Calcular'), findsOneWidget);
    expect(find.text('Cronológico'), findsNothing);
    expect(find.text('Pedidos'), findsOneWidget);

    // Por Mesas is the default.
    expect(find.text('MESA 1'), findsOneWidget);
    expect(find.text('MESA 3'), findsOneWidget);

    await tester.tap(find.text('Barra'));
    await tester.pumpAndSettle();

    // One small card per product with the consolidated total, under its category.
    expect(find.text('OTROS'), findsOneWidget);
    expect(find.text('· 4'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('Michelada Póker'), findsOneWidget);
    expect(find.text('M1 · M3'), findsOneWidget);
  });

  testWidgets('tapping a bar card opens the sheet and Entregar todo delivers every line',
      (tester) async {
    final pendingItems = [
      PendingRadarItem(
        item: makeItem(id: 101, sessionId: 10, name: 'Gin Tonic', quantity: 1),
        tableNumber: 1,
      ),
      PendingRadarItem(
        item: makeItem(id: 102, sessionId: 20, name: 'Gin Tonic', quantity: 2),
        tableNumber: 2,
      ),
    ];
    List<int>? delivered;

    await tester.pumpWidget(app(pendingItems, [
      deliverItemsBatchProvider.overrideWith(
        (ref) => (ids) async {
          delivered = ids;
          return null;
        },
      ),
    ]));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Barra'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Gin Tonic'));
    await tester.pumpAndSettle();
    expect(find.text('3× Gin Tonic'), findsOneWidget);

    await tester.tap(find.text('Entregar todo (3)'));
    await tester.pumpAndSettle();

    expect(delivered, equals([101, 102]));
  });

  testWidgets('the sheet delivers one table at a time', (tester) async {
    final pendingItems = [
      PendingRadarItem(
        item: makeItem(
          id: 201,
          sessionId: 10,
          name: 'Cuba Libre',
          quantity: 1,
          orderedAt: now.subtract(const Duration(minutes: 3)),
        ),
        tableNumber: 5,
      ),
      PendingRadarItem(
        item: makeItem(id: 202, sessionId: 20, name: 'Cuba Libre', quantity: 3),
        tableNumber: 7,
      ),
    ];
    List<int>? delivered;

    await tester.pumpWidget(app(pendingItems, [
      deliverItemsBatchProvider.overrideWith(
        (ref) => (ids) async {
          delivered = ids;
          return null;
        },
      ),
    ]));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Barra'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cuba Libre'));
    await tester.pumpAndSettle();

    // Oldest table first: Mesa 5 (id 201), then Mesa 7 (id 202).
    expect(find.text('Mesa 7'), findsOneWidget);
    await tester.tap(find.text('Entregar').last);
    await tester.pumpAndSettle();

    expect(delivered, equals([202]));
  });

  testWidgets('Calcular counts picked lines and sums their value', (tester) async {
    final pendingItems = [
      PendingRadarItem(
        item: makeItem(id: 1, sessionId: 10, name: 'Aguila', quantity: 2),
        tableNumber: 1,
      ),
      PendingRadarItem(
        item: makeItem(id: 2, sessionId: 20, name: 'Poker', quantity: 1),
        tableNumber: 2,
      ),
    ];
    await tester.pumpWidget(app(pendingItems, []));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Calcular'));
    await tester.pumpAndSettle();
    expect(find.text('SELECCIONADO · 0 UNIDADES'), findsOneWidget);
    expect(find.text('Todo lo pendiente: \$ 30.000'), findsOneWidget);
    // Calculating replaces the delivery buttons.
    expect(find.textContaining('Entregar todo'), findsNothing);

    await tester.tap(find.text('2× Aguila'));
    await tester.pumpAndSettle();
    expect(find.text('SELECCIONADO · 2 UNIDADES'), findsOneWidget);
    expect(find.text('\$ 20.000'), findsOneWidget);

    await tester.tap(find.text('Todo'));
    await tester.pumpAndSettle();
    expect(find.text('SELECCIONADO · 3 UNIDADES'), findsOneWidget);

    await tester.tap(find.text('Limpiar'));
    await tester.pumpAndSettle();
    expect(find.text('SELECCIONADO · 0 UNIDADES'), findsOneWidget);

    // Leaving Calcular brings the delivery buttons back.
    await tester.tap(find.text('Calcular'));
    await tester.pumpAndSettle();
    expect(find.text('Entregar todo (1)'), findsNWidgets(2));
  });

  Future<void> pumpRadar(
    WidgetTester tester,
    List<PendingRadarItem> pending, {
    required Future<Failure?> Function(List<int>) deliver,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          radarClockProvider.overrideWith((ref) => Stream.value(now)),
          // La base "nunca confirma": el stream sigue entregando los pendientes.
          pendingRadarItemsProvider.overrideWith((ref) => Stream.value(pending)),
          deliverItemsBatchProvider.overrideWith((ref) => deliver),
        ],
        child: const MaterialApp(home: RadarScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Barra'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aguila'));
    await tester.pumpAndSettle();
  }

  testWidgets('delivered rows disappear at once even before the database confirms', (tester) async {
    final pending = [
      PendingRadarItem(
        item: makeItem(id: 301, sessionId: 10, name: 'Aguila', quantity: 2),
        tableNumber: 1,
      ),
    ];
    await pumpRadar(tester, pending, deliver: (_) async => null);

    expect(find.text('2× Aguila'), findsOneWidget);
    await tester.tap(find.text('Entregar'));
    await tester.pumpAndSettle();

    // Gone at once, and the sheet closed with it.
    expect(find.text('2× Aguila'), findsNothing);
    expect(find.text('Sin pedidos pendientes'), findsOneWidget);

    // Red de seguridad: tras 8 s sin confirmación la fila vuelve a mostrarse.
    await tester.pump(const Duration(seconds: 9));
    expect(find.text('Aguila'), findsOneWidget);
  });

  testWidgets('a failed delivery brings the rows back', (tester) async {
    final pending = [
      PendingRadarItem(
        item: makeItem(id: 401, sessionId: 10, name: 'Aguila', quantity: 1),
        tableNumber: 1,
      ),
    ];
    await pumpRadar(
      tester,
      pending,
      deliver: (_) async => const DatabaseFailure(message: 'boom'),
    );

    await tester.tap(find.text('Entregar'));
    await tester.pumpAndSettle();

    expect(find.text('Sin pedidos pendientes'), findsNothing);
    expect(find.text('Aguila'), findsOneWidget);
  });
}

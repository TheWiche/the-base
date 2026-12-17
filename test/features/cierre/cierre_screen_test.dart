import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:the_base/core/errors/failures.dart';
import 'package:the_base/core/errors/result.dart';
import 'package:the_base/features/base_management/domain/entities/wallet_summary.dart';
import 'package:the_base/features/cierre/domain/entities/cierre_blocker.dart';
import 'package:the_base/features/cierre/domain/entities/shift_report.dart';
import 'package:the_base/features/cierre/domain/repositories/i_cierre_repository.dart';
import 'package:the_base/features/cierre/presentation/providers/cierre_providers.dart';
import 'package:the_base/features/cierre/presentation/screens/cierre_screen.dart';
import 'package:the_base/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:the_base/features/orders/presentation/providers/order_providers.dart';
import 'package:the_base/features/tables/domain/entities/table_session_entity.dart';

/// Counts closings and lets the test decide when (and how) they finish.
class _FakeCierreRepository implements ICierreRepository {
  int calls = 0;
  final gate = Completer<Result<void>>();

  @override
  Future<Result<void>> finalizeShift() {
    calls++;
    return gate.future;
  }

  @override
  Stream<ShiftReport> watchShiftReport() => const Stream.empty();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_CO', null);
  });

  const dummyWallet = WalletSummary(
    transactions: [],
    initialBase: 100000,
    totalIncreases: 0,
    totalDecreases: 0,
    totalLiquorDebt: 0,
    cashPaymentsTotal: 50000,
    verifiedTransfersTotal: 30000,
    transferTipsTotal: 5000,
  );

  final dummyReport = ShiftReport(
    startedAt: DateTime(2026, 5, 1, 18, 5),
    endedAt: DateTime(2026, 5, 2, 1, 30),
    tablesCount: 2,
    unitsSold: 6,
    grossSales: 80000,
    standardSales: 80000,
    liquorSales: 0,
    cashSales: 50000,
    transferSales: 30000,
    standaloneTransfers: 0,
    tipsTotal: 5000,
    avgTicket: 40000,
    cancelledCount: 0,
    categories: const [ShiftReportLine(name: 'Cervezas', units: 6, total: 80000)],
    products: const [ShiftReportLine(name: 'Aguila', units: 6, total: 80000)],
    tables: [
      ShiftReportTable(
        tableNumber: 1,
        apodo: 'Terraza',
        openedAt: DateTime(2026, 5, 1, 19),
        units: 4,
        total: 50000,
        cash: 50000,
        transfer: 0,
      ),
    ],
  );

  List<Override> baseOverrides(CierreValidationResult validation) => [
        cierreValidationProvider.overrideWithValue(validation),
        enrichedWalletSummaryProvider
            .overrideWithValue(const AsyncData(dummyWallet)),
        shiftReportProvider.overrideWith((ref) => Stream.value(dummyReport)),
        closedSessionsProvider.overrideWith((ref) async => []),
      ];

  /// Tall viewport so the whole screen (and its button) is on screen.
  void tallScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Widget app(List<Override> overrides) {
    final router = GoRouter(
      initialLocation: '/cierre',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => const Scaffold(body: Text('INICIO')),
        ),
        GoRoute(path: '/cierre', builder: (_, __) => const CierreScreen()),
      ],
    );
    return ProviderScope(
      overrides: overrides,
      child: MaterialApp.router(routerConfig: router),
    );
  }

  testWidgets(
      'CierreScreen shows BLOQUEADO and disables Finalizar Jornada when blockers exist',
      (tester) async {
    tallScreen(tester);
    final openSession = TableSessionEntity(
      id: 1,
      tableNumber: 3,
      apodo: 'Terraza',
      openedAt: DateTime.now(),
      status: TableStatus.open,
    );
    final validationBlocked = CierreValidationResult(
      blockers: [
        OpenTablesBlocker(sessions: [openSession]),
        const PendingRadarBlocker(count: 2),
      ],
    );

    await tester.pumpWidget(app(baseOverrides(validationBlocked)));
    await tester.pumpAndSettle();

    expect(find.text('BLOQUEADO'), findsOneWidget);
    expect(find.text('Cierre Bloqueado (Cierre Blindado)'), findsOneWidget);
    expect(find.text('2 condiciones deben resolverse antes de finalizar la jornada.'),
        findsOneWidget);

    expect(find.text('Mesas con Saldo Pendiente'), findsOneWidget);
    expect(find.textContaining('1 mesa abierta: Terraza · M3.'), findsOneWidget);
    expect(find.text('Pedidos Pendientes en el Radar'), findsOneWidget);
    expect(find.textContaining('2 ítems pendientes sin entregar'), findsOneWidget);

    final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'FINALIZAR JORNADA'));
    expect(button.onPressed, isNull);
    expect(find.text('Resuelve los bloqueos antes de finalizar la jornada'),
        findsOneWidget);

    // Blocked: the sales report is not shown yet.
    expect(find.text('VENTAS DEL MESERO'), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('CierreScreen shows the shift report and an enabled button when free',
      (tester) async {
    tallScreen(tester);
    await tester.pumpWidget(
        app(baseOverrides(const CierreValidationResult(blockers: []))));
    await tester.pumpAndSettle();

    expect(find.text('LIBRE'), findsOneWidget);
    expect(find.text('Cierre Desbloqueado'), findsOneWidget);

    // Ticket with the sales report
    expect(find.text('VENTAS DEL MESERO'), findsOneWidget);
    expect(find.text('TOTAL VENDIDO'), findsOneWidget);
    expect(find.text('\$ 80.000'), findsWidgets);
    expect(find.text('CÓMO SE COBRÓ'), findsOneWidget);
    expect(find.text('Cervezas (6)'), findsOneWidget);
    expect(find.text('6× Aguila'), findsOneWidget);
    expect(find.text('Terraza · M1'), findsOneWidget);

    // Cash accounts card
    expect(find.text('CUENTAS CON CAJA'), findsOneWidget);
    expect(find.text('Deuda Total con Caja'), findsOneWidget);
    expect(find.text('Efectivo Esperado en Mano'), findsOneWidget);

    final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'FINALIZAR JORNADA'));
    expect(button.onPressed, isNotNull);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('CierreScreen waits for data instead of evaluating half-loaded blockers',
      (tester) async {
    tallScreen(tester);
    await tester.pumpWidget(app([
      ...baseOverrides(const CierreValidationResult(blockers: [], isLoading: true)),
    ]));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('LIBRE'), findsNothing);
    expect(find.text('FINALIZAR JORNADA'), findsNothing);
  });

  testWidgets('a rapid double tap on confirm closes the shift only once',
      (tester) async {
    tallScreen(tester);
    final fake = _FakeCierreRepository();
    await tester.pumpWidget(app([
      ...baseOverrides(const CierreValidationResult(blockers: [])),
      cierreRepositoryProvider.overrideWithValue(fake),
    ]));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'FINALIZAR JORNADA'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmar Cierre de Jornada'), findsOneWidget);

    final confirm = find.widgetWithText(FilledButton, 'FINALIZAR JORNADA').last;
    await tester.tap(confirm);
    await tester.pump();
    // Second tap while the first closing is still running.
    await tester.tap(find.text('Guardando jornada...'), warnIfMissed: false);
    await tester.pump();

    expect(fake.calls, 1);
    expect(find.text('Guardando jornada...'), findsOneWidget);

    fake.gate.complete(const Ok(null));
    await tester.pumpAndSettle();

    expect(fake.calls, 1);
    expect(find.text('INICIO'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); // let the toast expire
  });

  testWidgets('a rejected closing shows the reason and stays on Cierre',
      (tester) async {
    tallScreen(tester);
    final fake = _FakeCierreRepository();
    await tester.pumpWidget(app([
      ...baseOverrides(const CierreValidationResult(blockers: [])),
      cierreRepositoryProvider.overrideWithValue(fake),
    ]));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'FINALIZAR JORNADA'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'FINALIZAR JORNADA').last);
    await tester.pump();

    fake.gate.complete(const Err(
      BusinessRuleFailure(message: 'Aún hay mesas abiertas: Mesa 7.'),
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('Aún hay mesas abiertas: Mesa 7.'), findsOneWidget);
    expect(find.text('Confirmar Cierre de Jornada'), findsNothing);
    expect(find.text('INICIO'), findsNothing);
    expect(find.text('LIBRE'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); // let the toast expire
  });
}

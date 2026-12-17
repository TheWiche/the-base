import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:the_base/core/settings/bar_settings_provider.dart';
import 'package:the_base/core/utils/pwa_formatters.dart';
import 'package:the_base/features/cierre/domain/entities/shift_report.dart';
import 'package:the_base/features/shift_history/data/models/shift_snapshot.dart';
import 'package:the_base/features/shift_history/data/shift_stats.dart';
import 'package:the_base/features/shift_history/presentation/providers/shift_history_providers.dart';
import 'package:the_base/features/shift_history/presentation/screens/reports_screen.dart';
import 'package:the_base/features/shift_history/presentation/screens/shift_history_detail_screen.dart';
import 'package:the_base/features/shift_history/presentation/screens/shift_history_screen.dart';

class _FakeBarName extends BarNameNotifier {
  @override
  String build() => 'LA BONANZA';
}

ShiftReport _report({
  required int gross,
  required int tables,
  List<ShiftReportLine> products = const [],
}) =>
    ShiftReport(
      startedAt: DateTime(2026, 5, 1, 18),
      endedAt: DateTime(2026, 5, 2, 1),
      tablesCount: tables,
      unitsSold: 10,
      grossSales: gross,
      standardSales: gross,
      liquorSales: 0,
      cashSales: gross,
      transferSales: 0,
      standaloneTransfers: 0,
      tipsTotal: 0,
      avgTicket: tables == 0 ? 0 : gross ~/ tables,
      cancelledCount: 0,
      categories: const [],
      products: products,
      tables: const [],
    );

ShiftSnapshot _snap(
  int id,
  DateTime at, {
  required int profit,
  ShiftReport? report,
  int cash = 100000,
  int transfers = 50000,
}) =>
    ShiftSnapshot()
      ..id = id
      ..snapshotAt = at
      ..initialBase = 300000
      ..totalIncreases = 100000
      ..totalDecreases = 0
      ..totalLiquorDebt = 0
      ..verifiedTransfersTotal = transfers
      ..cashPaymentsTotal = cash
      ..servedStandardItemsTotal = 20000
      ..transferTipsTotal = 0
      ..cashInHand = 380000
      ..totalDebt = 400000
      ..availableBalance = 430000
      ..netProfit = profit
      ..reportJson = report?.encode();

void main() {
  group('formatters', () {
    test('match the PWA output', () {
      final d = DateTime(2026, 5, 4, 19, 5); // lunes
      expect(formatDateLong(d), 'Lunes 4 de mayo 2026 · 19:05');
      expect(formatDateShort(d), '04 may 2026 · 19:05');
      expect(formatDayMonth(d), '4/5');
      expect(formatDateLong(DateTime(2026, 5, 3, 8)), 'Domingo 3 de mayo 2026 · 08:00');
    });
  });

  group('ShiftStats.compute', () {
    test('is null without shifts', () {
      expect(ShiftStats.compute(const []), isNull);
    });

    test('keeps legacy shifts out of the sales stats', () {
      final newest = _snap(3, DateTime(2026, 5, 3),
          profit: 50000,
          report: _report(gross: 200000, tables: 4, products: const [
            ShiftReportLine(name: 'Aguila', units: 10, total: 50000),
            ShiftReportLine(name: 'Papas', units: 2, total: 14000),
          ]));
      final mid = _snap(2, DateTime(2026, 5, 2),
          profit: -10000,
          report: _report(gross: 100000, tables: 2, products: const [
            ShiftReportLine(name: 'Aguila', units: 5, total: 25000),
          ]));
      final legacy = _snap(1, DateTime(2026, 5, 1), profit: 30000);

      final s = ShiftStats.compute([newest, mid, legacy])!;
      expect(s.totalRevenue, 300000);
      expect(s.avgRevenue, 150000);
      expect(s.legacyShifts, 1);
      expect(s.totalTables, 6);
      expect(s.totalProfit, 70000);
      expect(s.avgProfit, 23333);
      expect(s.topProducts.map((p) => p.name), ['Aguila', 'Papas']);
      expect(s.topProducts.first.units, 15);
      expect(s.topProducts.first.total, 75000);
      expect(s.best.id, 3);
      expect(s.worst.id, 2);
    });

    test('chart holds the last 14 shifts, oldest first', () {
      final list = [
        for (var i = 20; i >= 1; i--) _snap(i, DateTime(2026, 5, i), profit: i * 1000),
      ];
      final s = ShiftStats.compute(list)!;
      expect(s.chartData.length, 14);
      expect(s.chartData.first.id, 7); // newest 14 are ids 20..7
      expect(s.chartData.last.id, 20);
      expect(s.maxAbs, 20000);
    });

    test('ties keep the newest shift as best and worst', () {
      final a = _snap(2, DateTime(2026, 5, 2), profit: 5000);
      final b = _snap(1, DateTime(2026, 5, 1), profit: 5000);
      final s = ShiftStats.compute([a, b])!;
      expect(s.best.id, 2);
      expect(s.worst.id, 2);
    });
  });

  Widget app(Widget home, List<Override> overrides) {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => home),
      GoRoute(
          path: '/cierre/historial/:id',
          builder: (_, s) => Scaffold(body: Text('DETALLE ${s.pathParameters['id']}'))),
      GoRoute(path: '/reportes', builder: (_, __) => const Scaffold(body: Text('REPORTES'))),
    ]);
    return ProviderScope(
      overrides: [barNameProvider.overrideWith(_FakeBarName.new), ...overrides],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  void tall(WidgetTester t) {
    t.view.physicalSize = const Size(800, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  testWidgets('history lists shifts newest first and opens the detail', (t) async {
    tall(t);
    final snaps = [
      _snap(2, DateTime(2026, 5, 4, 23, 30),
          profit: 45000, report: _report(gross: 250000, tables: 5)),
      _snap(1, DateTime(2026, 5, 3, 22), profit: -8000),
    ];
    await t.pumpWidget(
        app(const ShiftHistoryScreen(), [shiftHistoryProvider.overrideWith((ref) async => snaps)]));
    await t.pumpAndSettle();

    expect(find.text('Historial de Turnos'), findsOneWidget);
    expect(find.text('2 turnos cerrados'), findsOneWidget);
    expect(find.text('TURNO #2'), findsOneWidget);
    expect(find.text('TURNO #1'), findsOneWidget);
    expect(find.text('Lunes 4 de mayo 2026 · 23:30'), findsOneWidget);
    // With report: sales + tables. Legacy: money collected.
    expect(find.text('VENDIDO · 5 MESAS'), findsOneWidget);
    expect(find.text('\$ 250.000'), findsOneWidget);
    expect(find.text('\$ 150.000'), findsOneWidget);
    expect(find.text('+\$ 45.000'), findsOneWidget);
    expect(find.text('-\$ 8.000'), findsOneWidget);

    await t.tap(find.text('TURNO #2'));
    await t.pumpAndSettle();
    expect(find.text('DETALLE 2'), findsOneWidget);
  });

  testWidgets('history empty state and Reportes button', (t) async {
    tall(t);
    await t.pumpWidget(app(const ShiftHistoryScreen(),
        [shiftHistoryProvider.overrideWith((ref) async => <ShiftSnapshot>[])]));
    await t.pumpAndSettle();

    expect(find.text('0 turnos cerrados'), findsOneWidget);
    expect(find.text('Sin turnos finalizados'), findsOneWidget);

    await t.tap(find.text('Reportes'));
    await t.pumpAndSettle();
    expect(find.text('REPORTES'), findsOneWidget);
  });

  testWidgets('detail shows the saved sales report and the money totals', (t) async {
    tall(t);
    final snap = _snap(7, DateTime(2026, 5, 4, 23, 30),
        profit: 45000,
        report: _report(gross: 250000, tables: 5, products: const [
          ShiftReportLine(name: 'Aguila', units: 10, total: 50000),
        ]));
    await t.pumpWidget(app(const ShiftHistoryDetailScreen(shiftId: 7),
        [shiftSnapshotByIdProvider(7).overrideWith((ref) async => snap)]));
    await t.pumpAndSettle();

    expect(find.text('Resumen de Turno'), findsOneWidget);
    expect(find.text('LA BONANZA'), findsOneWidget);
    expect(find.text('VENTAS DEL MESERO'), findsOneWidget);
    expect(find.text('10× Aguila'), findsOneWidget);
    expect(find.text('CUENTAS CON CAJA · BASE'), findsOneWidget);
    expect(find.text('DEUDA TOTAL'), findsOneWidget);
    expect(find.text('COBROS DE CAJA'), findsOneWidget);
    expect(find.text('SALDO DISPONIBLE'), findsOneWidget);
    expect(find.text('UTILIDAD NETA'), findsOneWidget);
    expect(find.text('+\$ 45.000'), findsOneWidget);
    expect(find.textContaining('versión anterior'), findsNothing);
  });

  testWidgets('detail of an old shift explains it has no product detail', (t) async {
    tall(t);
    final snap = _snap(8, DateTime(2026, 5, 1), profit: 1000);
    await t.pumpWidget(app(const ShiftHistoryDetailScreen(shiftId: 8),
        [shiftSnapshotByIdProvider(8).overrideWith((ref) async => snap)]));
    await t.pumpAndSettle();

    expect(find.text('TOTAL VENDIDO'), findsOneWidget);
    expect(find.textContaining('versión anterior'), findsOneWidget);
    expect(find.text('\$ 150.000'), findsOneWidget);
  });

  testWidgets('detail of a missing shift says so', (t) async {
    tall(t);
    await t.pumpWidget(app(const ShiftHistoryDetailScreen(shiftId: 99),
        [shiftSnapshotByIdProvider(99).overrideWith((ref) async => null)]));
    await t.pumpAndSettle();
    expect(find.text('Turno no encontrado'), findsOneWidget);
    expect(find.text('No se encontró este resumen de turno.'), findsOneWidget);
  });

  testWidgets('reports show totals, chart, top products and best/worst', (t) async {
    tall(t);
    final snaps = [
      _snap(3, DateTime(2026, 5, 3),
          profit: 50000,
          report: _report(gross: 200000, tables: 4, products: const [
            ShiftReportLine(name: 'Aguila', units: 10, total: 50000),
          ])),
      _snap(2, DateTime(2026, 5, 2), profit: -10000),
    ];
    await t.pumpWidget(
        app(const ReportsScreen(), [shiftHistoryProvider.overrideWith((ref) async => snaps)]));
    await t.pumpAndSettle();

    expect(find.text('LA BONANZA · Analítica de turnos'), findsOneWidget);
    expect(find.text('RESUMEN GENERAL'), findsOneWidget);
    expect(find.text('2 turnos registrados'), findsOneWidget);
    expect(find.text('Total vendido'), findsOneWidget);
    expect(find.text('1 (no incluidos)'), findsOneWidget);
    expect(find.text('Mesas atendidas'), findsOneWidget);
    expect(find.text('UTILIDAD ÚLTIMOS 2 TURNOS'), findsOneWidget);
    expect(find.text('3/5'), findsOneWidget);
    expect(find.text('10× Aguila'), findsOneWidget);
    expect(find.text('MEJOR TURNO'), findsOneWidget);
    expect(find.text('PEOR TURNO'), findsOneWidget);
  });

  testWidgets('reports with a single shift hide the worst-shift card', (t) async {
    tall(t);
    await t.pumpWidget(app(const ReportsScreen(), [
      shiftHistoryProvider
          .overrideWith((ref) async => [_snap(1, DateTime(2026, 5, 1), profit: 1000)]),
    ]));
    await t.pumpAndSettle();
    expect(find.text('MEJOR TURNO'), findsOneWidget);
    expect(find.text('PEOR TURNO'), findsNothing);
  });

  testWidgets('reports empty state', (t) async {
    tall(t);
    await t.pumpWidget(app(const ReportsScreen(),
        [shiftHistoryProvider.overrideWith((ref) async => <ShiftSnapshot>[])]));
    await t.pumpAndSettle();
    expect(find.text('Sin turnos cerrados'), findsOneWidget);
  });
}

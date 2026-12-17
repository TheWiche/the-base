import '../../cierre/domain/entities/shift_report.dart';
import 'models/shift_snapshot.dart';

/// Reporte de ventas guardado en el snapshot; null en turnos de versiones
/// anteriores (sin detalle de productos ni mesas).
extension ShiftSnapshotReport on ShiftSnapshot {
  ShiftReport? get report => ShiftReport.tryDecode(reportJson);
}

/// Una línea de "productos más vendidos" sumada entre turnos.
final class ProductTotal {
  const ProductTotal({required this.name, required this.units, required this.total});

  final String name;
  final int units;
  final int total;
}

/// Analítica de todos los turnos guardados (`ReportsScreen` de la PWA).
///
/// Las ventas (`grossSales`) solo existen en turnos cerrados con reporte; los
/// antiguos solo conocen el dinero cobrado, que es otra métrica, así que
/// quedan fuera de las estadísticas de ventas ([legacyShifts]).
final class ShiftStats {
  const ShiftStats({
    required this.totalRevenue,
    required this.avgRevenue,
    required this.legacyShifts,
    required this.totalTables,
    required this.totalProfit,
    required this.avgProfit,
    required this.topProducts,
    required this.best,
    required this.worst,
    required this.chartData,
    required this.maxAbs,
  });

  final int totalRevenue;
  final int avgRevenue;
  final int legacyShifts;
  final int totalTables;
  final int totalProfit;
  final int avgProfit;
  final List<ProductTotal> topProducts;
  final ShiftSnapshot best;
  final ShiftSnapshot worst;

  /// Hasta los últimos 14 turnos, del más viejo al más nuevo.
  final List<ShiftSnapshot> chartData;
  final int maxAbs;

  /// [snapshots] llega del más nuevo al más viejo. Null si no hay turnos.
  static ShiftStats? compute(List<ShiftSnapshot> snapshots, {int topN = 8}) {
    if (snapshots.isEmpty) return null;

    var totalRevenue = 0;
    var salesShifts = 0;
    var totalProfit = 0;
    var totalTables = 0;
    final products = <String, ProductTotal>{};
    var best = snapshots.first;
    var worst = snapshots.first;

    for (final s in snapshots) {
      final report = s.report;
      if (report != null) {
        totalRevenue += report.grossSales;
        salesShifts += 1;
        totalTables += report.tablesCount;
        for (final p in report.products) {
          final acc = products[p.name];
          products[p.name] = ProductTotal(
            name: p.name,
            units: (acc?.units ?? 0) + p.units,
            total: (acc?.total ?? 0) + p.total,
          );
        }
      }
      totalProfit += s.netProfit;
      if (s.netProfit > best.netProfit) best = s;
      if (s.netProfit < worst.netProfit) worst = s;
    }

    final chartData = snapshots.take(14).toList().reversed.toList();
    final maxAbs = chartData
        .map((s) => s.netProfit.abs())
        .fold<int>(1, (a, b) => a > b ? a : b);
    final topProducts = products.values.toList()
      ..sort((a, b) => b.total.compareTo(a.total));

    return ShiftStats(
      totalRevenue: totalRevenue,
      avgRevenue: salesShifts > 0 ? (totalRevenue / salesShifts + 0.5).floor() : 0,
      legacyShifts: snapshots.length - salesShifts,
      totalTables: totalTables,
      totalProfit: totalProfit,
      avgProfit: (totalProfit / snapshots.length + 0.5).floor(),
      topProducts: topProducts.take(topN).toList(),
      best: best,
      worst: worst,
      chartData: chartData,
      maxAbs: maxAbs,
    );
  }
}

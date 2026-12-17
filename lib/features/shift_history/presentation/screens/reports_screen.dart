import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/settings/bar_settings_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/pwa_formatters.dart';
import '../../../../core/widgets/master_ticket_view.dart';
import '../../../../core/widgets/pwa_page_header.dart';
import '../../../../core/widgets/receipt_widgets.dart';
import '../../data/models/shift_snapshot.dart';
import '../../data/shift_stats.dart';
import '../providers/shift_history_providers.dart';
import '../widgets/history_widgets.dart';

/// Reportes: analítica de todos los turnos guardados (`ReportsScreen` de la PWA).
class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(shiftHistoryProvider);
    final barName = ref.watch(barNameProvider);

    return Scaffold(
      body: Column(
        children: [
          PwaPageHeader(
            title: 'Reportes',
            subtitle: '$barName · Analítica de turnos',
            onBack: () => context.canPop() ? context.pop() : context.go('/'),
          ),
          Expanded(
            child: historyAsync.when(
              loading: () => const HistoryLoading('Calculando reportes...'),
              error: (_, __) =>
                  const HistoryLoading('Error al cargar el historial.'),
              data: (snapshots) {
                final stats = ShiftStats.compute(snapshots);
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                  children: [
                    if (stats == null)
                      const HistoryEmptyCard(
                        icon: LucideIcons.chartColumn,
                        iconSize: 40,
                        title: 'Sin turnos cerrados',
                        message:
                            'Completa al menos un Cierre Blindado para visualizar comparativas y tendencias de utilidad.',
                      )
                    else
                      ..._content(context, snapshots, stats),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _content(
    BuildContext context,
    List<ShiftSnapshot> snapshots,
    ShiftStats stats,
  ) {
    final soft = Theme.of(context).colorScheme.onSurfaceVariant;
    Color signColor(int v) => v >= 0 ? AppColors.statusGreen : AppColors.statusRed;

    return [
      MasterTicketView(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'RESUMEN GENERAL',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'SpaceMono',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${snapshots.length} ${snapshots.length == 1 ? 'turno registrado' : 'turnos registrados'}',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'SpaceMono', fontSize: 11, color: soft),
              ),
              const DashedDivider(padding: EdgeInsets.symmetric(vertical: 10)),
              ReceiptRow(
                  label: 'Total vendido', value: stats.totalRevenue.toCop, bold: true),
              ReceiptRow(
                  label: 'Vendido promedio por turno',
                  value: stats.avgRevenue.toCop),
              if (stats.legacyShifts > 0)
                ReceiptRow(
                  label: 'Turnos antiguos sin detalle de ventas',
                  value: '${stats.legacyShifts} (no incluidos)',
                ),
              if (stats.totalTables > 0)
                ReceiptRow(
                    label: 'Mesas atendidas', value: '${stats.totalTables}'),
              ReceiptRow(
                label: 'Ganancia total',
                value: stats.totalProfit.toSignedCop,
                bold: true,
                color: signColor(stats.totalProfit),
              ),
              ReceiptRow(
                label: 'Promedio por turno',
                value: stats.avgProfit.toSignedCop,
                color: signColor(stats.avgProfit),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      _ProfitChartCard(stats: stats),
      if (stats.topProducts.isNotEmpty) ...[
        const SizedBox(height: 16),
        MasterTicketView(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const TicketSectionTitle(
                    'PRODUCTOS MÁS VENDIDOS (TODOS LOS TURNOS)'),
                for (final p in stats.topProducts)
                  ReceiptRow(
                      label: '${p.units}× ${p.name}', value: p.total.toCop),
              ],
            ),
          ),
        ),
      ],
      const SizedBox(height: 16),
      _ShiftExtremeCard(
        label: 'MEJOR TURNO',
        icon: LucideIcons.award,
        color: AppColors.statusGreen,
        snapshot: stats.best,
        onTap: () => context.push('/cierre/historial/${stats.best.id}'),
      ),
      if (snapshots.length > 1) ...[
        const SizedBox(height: 12),
        _ShiftExtremeCard(
          label: 'PEOR TURNO',
          icon: LucideIcons.trendingDown,
          color: AppColors.statusRed,
          snapshot: stats.worst,
          onTap: () => context.push('/cierre/historial/${stats.worst.id}'),
        ),
      ],
    ];
  }
}

/// Barras de utilidad de los últimos turnos (hasta 14), del más viejo al más nuevo.
class _ProfitChartCard extends StatelessWidget {
  const _ProfitChartCard({required this.stats});

  final ShiftStats stats;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'UTILIDAD ÚLTIMOS ${stats.chartData.length} TURNOS',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              Text(
                'Cronológico',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 150,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < stats.chartData.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(
                      child: _ChartBar(
                        snapshot: stats.chartData[i],
                        maxAbs: stats.maxAbs,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartBar extends StatelessWidget {
  const _ChartBar({required this.snapshot, required this.maxAbs});

  final ShiftSnapshot snapshot;
  final int maxAbs;

  @override
  Widget build(BuildContext context) {
    final pos = snapshot.netProfit >= 0;
    final pct = ((snapshot.netProfit.abs() / maxAbs) * 100).round().clamp(8, 100);
    return Tooltip(
      message:
          '${formatDayMonth(snapshot.snapshotAt)}: ${snapshot.netProfit.toSignedCop}',
      child: InkWell(
        onTap: () => context.push('/cierre/historial/${snapshot.id}'),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: FractionallySizedBox(
                  heightFactor: pct / 100,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 22),
                    decoration: BoxDecoration(
                      color: pos ? AppColors.statusGreen : AppColors.statusRed,
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(6)),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              formatDayMonth(snapshot.snapshotAt),
              maxLines: 1,
              style: TextStyle(
                fontFamily: 'SpaceMono',
                fontSize: 9.5,
                height: 1,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShiftExtremeCard extends StatelessWidget {
  const _ShiftExtremeCard({
    required this.label,
    required this.icon,
    required this.color,
    required this.snapshot,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final ShiftSnapshot snapshot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final profit = snapshot.netProfit;
    return PaperCard(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: color,
                  ),
                ),
                Text(
                  formatDateShort(snapshot.snapshotAt),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            profit.toSignedCop,
            style: TextStyle(
              fontFamily: 'SpaceMono',
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: profit >= 0 ? AppColors.statusGreen : AppColors.statusRed,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 8),
          Icon(LucideIcons.chevronRight, size: 17, color: scheme.onSurfaceVariant),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/pwa_formatters.dart';
import '../../../../core/widgets/pwa_page_header.dart';
import '../../data/models/shift_snapshot.dart';
import '../../data/shift_stats.dart';
import '../providers/shift_history_providers.dart';
import '../widgets/history_widgets.dart';

/// Historial de turnos cerrados, del más nuevo al más viejo
/// (`ShiftHistoryScreen` de la PWA). Tocar un turno abre su resumen.
class ShiftHistoryScreen extends ConsumerWidget {
  const ShiftHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(shiftHistoryProvider);
    final scheme = Theme.of(context).colorScheme;
    final count = historyAsync.valueOrNull?.length ?? 0;

    return Scaffold(
      body: Column(
        children: [
          PwaPageHeader(
            title: 'Historial de Turnos',
            subtitle: '$count ${count == 1 ? 'turno cerrado' : 'turnos cerrados'}',
            onBack: () =>
                context.canPop() ? context.pop() : context.go('/cierre'),
            actions: [
              InkWell(
                onTap: () => context.push('/reportes'),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: scheme.outline),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.chartColumn,
                          size: 15, color: AppColors.primary),
                      SizedBox(width: 6),
                      Text(
                        'Reportes',
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Expanded(
            child: historyAsync.when(
              loading: () =>
                  const HistoryLoading('Cargando historial de turnos...'),
              error: (e, _) => const HistoryLoading('Error al cargar el historial.'),
              data: (snapshots) => ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                children: [
                  if (snapshots.isEmpty)
                    const HistoryEmptyCard(
                      icon: LucideIcons.history,
                      title: 'Sin turnos finalizados',
                      message:
                          'Cada Cierre Blindado que completes guardará aquí la fotografía financiera del turno.',
                    )
                  else
                    for (var i = 0; i < snapshots.length; i++) ...[
                      if (i > 0) const SizedBox(height: 12),
                      _ShiftCard(
                        snapshot: snapshots[i],
                        turnNumber: snapshots.length - i,
                        onTap: () =>
                            context.push('/cierre/historial/${snapshots[i].id}'),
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

class _ShiftCard extends StatelessWidget {
  const _ShiftCard({
    required this.snapshot,
    required this.turnNumber,
    required this.onTap,
  });

  final ShiftSnapshot snapshot;
  final int turnNumber;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final report = snapshot.report;
    final profitColor =
        snapshot.netProfit >= 0 ? AppColors.statusGreen : AppColors.statusRed;
    final sold = report?.grossSales ??
        snapshot.cashPaymentsTotal + snapshot.verifiedTransfersTotal;

    return PaperCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TURNO #$turnNumber',
                      style: TextStyle(
                        fontFamily: 'SpaceMono',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatDateLong(snapshot.snapshotAt),
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(LucideIcons.chevronRight,
                  size: 18, color: scheme.onSurfaceVariant),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'VENDIDO${report != null ? ' · ${report.tablesCount} MESAS' : ''}',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Text(
                sold.toCop,
                style: const TextStyle(
                  fontFamily: 'SpaceMono',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.statusGreen,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.only(top: 12),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: scheme.outline)),
            ),
            child: Row(
              children: [
                Expanded(child: _MiniStat('DEUDA', snapshot.totalDebt.toCop)),
                Expanded(child: _MiniStat('EFECTIVO', snapshot.cashInHand.toCop)),
                Expanded(
                  child: _MiniStat(
                    'UTILIDAD',
                    snapshot.netProfit.toSignedCop,
                    color: profitColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.label, this.value, {this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            maxLines: 1,
            style: TextStyle(
              fontFamily: 'SpaceMono',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color ?? scheme.onSurface,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

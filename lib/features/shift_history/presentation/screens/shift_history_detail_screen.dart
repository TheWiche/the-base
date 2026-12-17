import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import 'package:share_plus/share_plus.dart';

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/settings/bar_settings_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/pwa_formatters.dart';
import '../../../../core/widgets/master_ticket_view.dart';
import '../../../../core/widgets/pwa_page_header.dart';
import '../../../../core/widgets/receipt_widgets.dart';
import '../../../cierre/presentation/widgets/shift_report_card.dart';
import '../../data/models/shift_snapshot.dart';
import '../../data/shift_stats.dart';
import '../providers/shift_history_providers.dart';
import '../widgets/history_widgets.dart';

/// Resumen de un turno finalizado (`ShiftHistoryDetailScreen` de la PWA):
/// qué se vendió (reporte guardado), cuentas con caja, cobros y utilidad.
class ShiftHistoryDetailScreen extends ConsumerWidget {
  const ShiftHistoryDetailScreen({super.key, required this.shiftId});

  final int shiftId;

  void _back(BuildContext context) =>
      context.canPop() ? context.pop() : context.go('/cierre/historial');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshotAsync = ref.watch(shiftSnapshotByIdProvider(shiftId));
    final barName = ref.watch(barNameProvider);

    return snapshotAsync.when(
      loading: () => Scaffold(
        body: Column(
          children: [
            PwaPageHeader(
                title: 'Detalle de Turno', onBack: () => _back(context)),
            const HistoryLoading('Cargando turno...'),
          ],
        ),
      ),
      error: (_, __) => Scaffold(
        body: Column(
          children: [
            PwaPageHeader(
                title: 'Detalle de Turno', onBack: () => _back(context)),
            const HistoryLoading('Error al cargar el turno.'),
          ],
        ),
      ),
      data: (snapshot) {
        if (snapshot == null) {
          return Scaffold(
            body: Column(
              children: [
                PwaPageHeader(
                    title: 'Turno no encontrado', onBack: () => _back(context)),
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'No se encontró este resumen de turno.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Nunito', fontSize: 14),
                  ),
                ),
              ],
            ),
          );
        }
        return Scaffold(
          body: Column(
            children: [
              PwaPageHeader(
                title: 'Resumen de Turno',
                subtitle: formatDateLong(snapshot.snapshotAt),
                onBack: () => _back(context),
                actions: [
                  PwaHeaderIconButton(
                    icon: LucideIcons.share2,
                    tooltip: 'Compartir o copiar resumen',
                    size: 19,
                    onTap: () => _share(snapshot, barName),
                  ),
                ],
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  child: _ShiftTicket(snapshot: snapshot, barName: barName),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _share(ShiftSnapshot s, String barName) {
    final report = s.report;
    const rule = '--------------------------------';
    final lines = [
      '═══ ${barName.toUpperCase()} ═══',
      'RESUMEN DE TURNO',
      formatDateLong(s.snapshotAt),
      rule,
      if (report != null) ...[...buildShiftReportLines(report), rule]
      else ...[
        'TOTAL VENDIDO: ${(s.cashPaymentsTotal + s.verifiedTransfersTotal).toCop}',
        rule,
      ],
      'Base inicial: ${s.initialBase.toCop}',
      'Incrementos: +${s.totalIncreases.toCop}',
      'Reducciones: -${s.totalDecreases.toCop}',
      if (s.totalLiquorDebt != 0) 'Deuda por licor: ${s.totalLiquorDebt.toSignedCop}',
      'DEUDA TOTAL: ${s.totalDebt.toCop}',
      rule,
      'Transferencias verificadas: ${s.verifiedTransfersTotal.toCop}',
      'Efectivo cobrado: ${s.cashPaymentsTotal.toCop}',
      if (s.standaloneTransfersTotal > 0)
        'Comprobantes sueltos (auditoría): ${s.standaloneTransfersTotal.toCop}',
      'Servido (productos): -${s.servedStandardItemsTotal.toCop}',
      if (s.transferTipsTotal > 0)
        'Propinas transferencia: +${s.transferTipsTotal.toCop}',
      'SALDO DISPONIBLE: ${s.availableBalance.toCop}',
      rule,
      'Efectivo en mano: ${s.cashInHand.toCop}',
      'UTILIDAD NETA: ${s.netProfit.toSignedCop}',
    ];
    Share.share(lines.join('\n'), subject: 'Resumen de Turno');
  }
}

class _ShiftTicket extends StatelessWidget {
  const _ShiftTicket({required this.snapshot, required this.barName});

  final ShiftSnapshot snapshot;
  final String barName;

  @override
  Widget build(BuildContext context) {
    final soft = Theme.of(context).colorScheme.onSurfaceVariant;
    final report = snapshot.report;
    final positive = snapshot.netProfit >= 0;
    final profitColor = positive ? AppColors.statusGreen : AppColors.statusRed;

    return MasterTicketView(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              barName.toUpperCase(),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'SpaceMono',
                fontSize: 17,
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'RESUMEN DE TURNO',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'SpaceMono',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              formatDateLong(snapshot.snapshotAt),
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'SpaceMono', fontSize: 11, color: soft),
            ),
            const DashedDivider(padding: EdgeInsets.symmetric(vertical: 12)),
            if (report != null)
              ShiftReportCard(report: report)
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const TicketSectionTitle('VENTAS DEL MESERO'),
                  ReceiptRow(
                    label: 'TOTAL VENDIDO',
                    value: (snapshot.cashPaymentsTotal +
                            snapshot.verifiedTransfersTotal)
                        .toCop,
                    bold: true,
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Turno guardado con una versión anterior: sin detalle de productos ni mesas.',
                      style: TextStyle(
                          fontFamily: 'SpaceMono', fontSize: 11, color: soft),
                    ),
                  ),
                ],
              ),
            const DashedDivider(padding: EdgeInsets.symmetric(vertical: 12)),
            const TicketSectionTitle('CUENTAS CON CAJA · BASE'),
            ReceiptRow(label: 'Base inicial', value: snapshot.initialBase.toCop),
            ReceiptRow(
                label: 'Incrementos', value: '+${snapshot.totalIncreases.toCop}'),
            ReceiptRow(
                label: 'Reducciones', value: '-${snapshot.totalDecreases.toCop}'),
            if (snapshot.totalLiquorDebt != 0)
              ReceiptRow(
                label: 'Deuda por licor',
                value: snapshot.totalLiquorDebt.toSignedCop,
                color: AppColors.statusOrange,
              ),
            const DashedDivider(padding: EdgeInsets.symmetric(vertical: 8)),
            ReceiptRow(
                label: 'DEUDA TOTAL', value: snapshot.totalDebt.toCop, bold: true),
            const DashedDivider(padding: EdgeInsets.symmetric(vertical: 12)),
            const TicketSectionTitle('COBROS DE CAJA'),
            ReceiptRow(
              label: 'Transferencias verificadas',
              value: snapshot.verifiedTransfersTotal.toCop,
            ),
            ReceiptRow(
                label: 'Efectivo cobrado', value: snapshot.cashPaymentsTotal.toCop),
            if (snapshot.standaloneTransfersTotal > 0)
              ReceiptRow(
                label: 'Comprobantes sueltos (auditoría)',
                value: snapshot.standaloneTransfersTotal.toCop,
                color: soft,
              ),
            ReceiptRow(
              label: 'Servido (productos)',
              value: '-${snapshot.servedStandardItemsTotal.toCop}',
            ),
            if (snapshot.transferTipsTotal > 0)
              ReceiptRow(
                label: 'Propinas de transferencia',
                value: '+${snapshot.transferTipsTotal.toCop}',
                color: AppColors.statusGreen,
              ),
            const DashedDivider(padding: EdgeInsets.symmetric(vertical: 8)),
            ReceiptRow(
              label: 'SALDO DISPONIBLE',
              value: snapshot.availableBalance.toCop,
              bold: true,
            ),
            const DashedDivider(padding: EdgeInsets.symmetric(vertical: 12)),
            ReceiptRow(
                label: 'Efectivo en mano', value: snapshot.cashInHand.toCop),
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: profitColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: profitColor),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'UTILIDAD NETA',
                    style: TextStyle(
                      fontFamily: 'SpaceMono',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: profitColor,
                    ),
                  ),
                  Text(
                    snapshot.netProfit.toSignedCop,
                    style: TextStyle(
                      fontFamily: 'SpaceMono',
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: profitColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

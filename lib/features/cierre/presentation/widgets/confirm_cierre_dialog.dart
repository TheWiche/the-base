import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/pwa_dialog.dart';
import '../../../base_management/domain/entities/wallet_summary.dart';
import '../../domain/entities/shift_report.dart';

/// Abre el diálogo "Confirmar Cierre de Jornada" (`ConfirmCierreDialog`).
///
/// [onConfirm] corre el cierre y devuelve `true` si salió bien. Mientras corre
/// el diálogo no se puede cerrar ni confirmar otra vez; al terminar se cierra
/// solo (con el mismo resultado) y la pantalla decide qué mostrar.
Future<bool> showConfirmCierreDialog({
  required BuildContext context,
  required int mesasHoy,
  required int incrementCount,
  required ShiftReport report,
  required WalletSummary summary,
  required Future<bool> Function() onConfirm,
}) async {
  final done = await showPwaDialog<bool>(
    context: context,
    // PopScope below blocks dismissal while the closing is running.
    barrierDismissible: true,
    builder: (_) => _ConfirmCierreContent(
      mesasHoy: mesasHoy,
      incrementCount: incrementCount,
      report: report,
      summary: summary,
      onConfirm: onConfirm,
    ),
  );
  return done ?? false;
}

class _ConfirmCierreContent extends StatefulWidget {
  const _ConfirmCierreContent({
    required this.mesasHoy,
    required this.incrementCount,
    required this.report,
    required this.summary,
    required this.onConfirm,
  });

  final int mesasHoy;
  final int incrementCount;
  final ShiftReport report;
  final WalletSummary summary;
  final Future<bool> Function() onConfirm;

  @override
  State<_ConfirmCierreContent> createState() => _ConfirmCierreContentState();
}

class _ConfirmCierreContentState extends State<_ConfirmCierreContent> {
  bool _finalizing = false;

  Future<void> _confirm() async {
    // Lock first: a rapid second tap must never start a second closing.
    if (_finalizing) return;
    setState(() => _finalizing = true);
    var ok = false;
    try {
      ok = await widget.onConfirm();
    } finally {
      if (mounted) Navigator.of(context).pop(ok);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final summary = widget.summary;
    final muted = TextStyle(
      fontFamily: 'Nunito',
      fontSize: 12,
      color: scheme.onSurfaceVariant,
    );

    Widget row(String label, String value,
        {Color? color, bool bold = false, TextStyle? style}) {
      final base = style ??
          TextStyle(
            fontFamily: 'Nunito',
            fontSize: 13.5,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
            color: scheme.onSurface,
          );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: Text(label, style: base)),
            const SizedBox(width: 8),
            Text(value, style: base.copyWith(color: color ?? base.color)),
          ],
        ),
      );
    }

    return PopScope(
      canPop: !_finalizing,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(LucideIcons.badgeCheck, size: 42, color: AppColors.statusGreen),
          const SizedBox(height: 8),
          Text(
            'Confirmar Cierre de Jornada',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  icon: LucideIcons.utensilsCrossed,
                  value: '${widget.mesasHoy}',
                  label: 'Mesas',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  icon: LucideIcons.trendingUp,
                  value: '${widget.incrementCount}',
                  label: 'Subidas base',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: scheme.outline)),
            ),
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              children: [
                row('Total Vendido', widget.report.grossSales.toCop,
                    color: AppColors.statusGreen, bold: true),
                if (summary.cashPaymentsTotal > 0)
                  row(' · Efectivo', summary.cashPaymentsTotal.toCop, style: muted),
                if (summary.verifiedTransfersTotal > 0)
                  row(' · Transferencias', summary.verifiedTransfersTotal.toCop,
                      style: muted),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: scheme.outline)),
            ),
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              children: [
                row('Deuda a Rendir en Caja', summary.totalDebt.toCop,
                    color: AppColors.statusRed, bold: true),
                if (summary.totalLiquorDebt > 0)
                  row(' · Por licores', summary.totalLiquorDebt.toCop,
                      style: muted.copyWith(color: AppColors.statusPurple)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Opacity(
            opacity: _finalizing ? 0.6 : 1,
            child: SizedBox(
              height: 50,
              child: FilledButton(
                onPressed: _finalizing ? null : _confirm,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.statusGreen,
                  disabledBackgroundColor: AppColors.statusGreen,
                  foregroundColor: Colors.black,
                  disabledForegroundColor: Colors.black,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  _finalizing ? 'Guardando jornada...' : 'FINALIZAR JORNADA',
                  style: const TextStyle(
                    fontFamily: 'Nunito',
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: _finalizing ? null : () => Navigator.of(context).pop(false),
            style: TextButton.styleFrom(
              foregroundColor: scheme.onSurfaceVariant,
              padding: const EdgeInsets.symmetric(vertical: 8),
            ),
            child: const Text(
              'Revisar',
              style: TextStyle(
                fontFamily: 'Nunito',
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.icon, required this.value, required this.label});

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 17, color: AppColors.primary),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontFamily: 'Nunito',
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: AppColors.primary,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

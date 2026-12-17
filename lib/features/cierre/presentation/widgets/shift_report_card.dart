import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/pwa_formatters.dart';
import '../../../../core/widgets/receipt_widgets.dart';
import '../../domain/entities/shift_report.dart';

const _mono = 'SpaceMono';

/// Bloque "¿qué vendió el mesero?" (`ShiftReportCard` de la PWA).
///
/// Se dibuja dentro de un `MasterTicketView`: lo usan la vista previa del
/// Cierre y el detalle de turnos anteriores.
class ShiftReportCard extends StatelessWidget {
  const ShiftReportCard({super.key, required this.report, this.maxProducts = 10});

  final ShiftReport report;
  final int maxProducts;

  @override
  Widget build(BuildContext context) {
    final products = report.products.take(maxProducts).toList();
    final hiddenProducts = report.products.length - products.length;
    final startedAt = report.startedAt;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionTitle('VENTAS DEL MESERO'),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.statusGreen.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.statusGreen),
          ),
          child: Column(
            children: [
              const Text(
                'TOTAL VENDIDO',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: AppColors.statusGreen,
                ),
              ),
              Text(
                report.grossSales.toCop,
                style: const TextStyle(
                  fontFamily: _mono,
                  fontSize: 26,
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.statusGreen,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              if (startedAt != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '${formatTimeHHmm(startedAt)} – ${formatTimeHHmm(report.endedAt)}',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.statusGreen.withValues(alpha: 0.8),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _Stat(label: 'MESAS', value: '${report.tablesCount}')),
            const SizedBox(width: 8),
            Expanded(child: _Stat(label: 'UNIDADES', value: '${report.unitsSold}')),
            const SizedBox(width: 8),
            Expanded(child: _Stat(label: 'TICKET PROM.', value: report.avgTicket.toCop)),
          ],
        ),
        const DashedDivider(padding: EdgeInsets.symmetric(vertical: 12)),
        const _SectionTitle('CÓMO SE COBRÓ'),
        _IconRow(
          icon: LucideIcons.banknote,
          color: AppColors.statusGreen,
          label: 'Efectivo',
          value: report.cashSales.toCop,
        ),
        _IconRow(
          icon: LucideIcons.smartphone,
          color: AppColors.statusBlue,
          label: 'Transferencias',
          value: report.transferSales.toCop,
        ),
        if (report.tipsTotal > 0)
          ReceiptRow(
            label: 'Propinas',
            value: report.tipsTotal.toCop,
            color: AppColors.primary,
          ),
        if (report.standaloneTransfers > 0)
          ReceiptRow(
            label: 'Comprobantes sueltos (no cuentan)',
            value: report.standaloneTransfers.toCop,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        const DashedDivider(padding: EdgeInsets.symmetric(vertical: 12)),
        const _SectionTitle('TIPO DE PRODUCTO'),
        ReceiptRow(
          label: 'Productos de cocina/bar',
          value: report.standardSales.toCop,
        ),
        ReceiptRow(label: 'Licores (botellas)', value: report.liquorSales.toCop),
        if (report.categories.isNotEmpty) ...[
          const DashedDivider(padding: EdgeInsets.symmetric(vertical: 12)),
          const _SectionTitle('POR CATEGORÍA'),
          for (final c in report.categories)
            ReceiptRow(label: '${c.name} (${c.units})', value: c.total.toCop),
        ],
        if (products.isNotEmpty) ...[
          const DashedDivider(padding: EdgeInsets.symmetric(vertical: 12)),
          const _SectionTitle('MÁS VENDIDOS'),
          for (final p in products)
            ReceiptRow(label: '${p.units}× ${p.name}', value: p.total.toCop),
          if (hiddenProducts > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '+ $hiddenProducts productos más',
                style: TextStyle(
                  fontFamily: _mono,
                  fontSize: 11.5,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
        if (report.tables.isNotEmpty) ...[
          const DashedDivider(padding: EdgeInsets.symmetric(vertical: 12)),
          const _SectionTitle('POR MESA', icon: LucideIcons.utensilsCrossed),
          for (final t in report.tables)
            ReceiptRow(label: t.inline, value: t.total.toCop),
        ],
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final soft = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: soft),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: TextStyle(
              fontFamily: _mono,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: soft,
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontFamily: _mono,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _IconRow extends StatelessWidget {
  const _IconRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 8),
        Expanded(child: ReceiptRow(label: label, value: value)),
      ],
    );
  }
}

/// Texto plano del reporte para WhatsApp / portapapeles.
List<String> buildShiftReportLines(ShiftReport report, {int maxProducts = 10}) {
  return [
    'TOTAL VENDIDO: ${report.grossSales.toCop}',
    '  · Efectivo:       ${report.cashSales.toCop}',
    '  · Transferencias: ${report.transferSales.toCop}',
    if (report.tipsTotal > 0) '  · Propinas:       ${report.tipsTotal.toCop}',
    'Mesas atendidas: ${report.tablesCount} · Unidades: ${report.unitsSold}',
    'Ticket promedio: ${report.avgTicket.toCop}',
    if (report.categories.isNotEmpty) ...[
      '',
      'Por categoría:',
      for (final c in report.categories) '  ${c.name} (${c.units}): ${c.total.toCop}',
    ],
    if (report.products.isNotEmpty) ...[
      '',
      'Más vendidos:',
      for (final p in report.products.take(maxProducts))
        '  ${p.units}× ${p.name}: ${p.total.toCop}',
    ],
    if (report.tables.isNotEmpty) ...[
      '',
      'Por mesa:',
      for (final t in report.tables) '  ${t.inline}: ${t.total.toCop}',
    ],
  ];
}

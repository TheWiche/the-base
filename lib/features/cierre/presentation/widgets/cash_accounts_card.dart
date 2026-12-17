import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../base_management/domain/entities/wallet_summary.dart';

/// Fila etiqueta / valor de las tarjetas de cierre (`OverviewRow` de la PWA).
class OverviewRow extends StatelessWidget {
  const OverviewRow({
    super.key,
    required this.label,
    required this.value,
    this.color,
    this.bold = false,
    this.small = false,
  });

  final String label;
  final String value;
  final Color? color;
  final bool bold;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: small ? 2 : 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: small ? 12.5 : 14.5,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                color: small ? scheme.onSurfaceVariant : scheme.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'SpaceMono',
              fontSize: bold ? 17 : (small ? 12.5 : 14.5),
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: color ?? scheme.onSurface,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// "CUENTAS CON CAJA": deuda, base, licores y efectivo esperado en mano.
class CashAccountsCard extends StatelessWidget {
  const CashAccountsCard({super.key, required this.summary});

  final WalletSummary summary;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final divider = Border(top: BorderSide(color: scheme.outline));
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outline),
        boxShadow: const [
          BoxShadow(
            color: AppColors.paperShadow,
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.chartColumn, size: 18, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(
                'CUENTAS CON CAJA',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(border: divider),
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              children: [
                OverviewRow(
                  label: 'Deuda Total con Caja',
                  value: summary.totalDebt.toCop,
                  color: AppColors.statusRed,
                  bold: true,
                ),
                OverviewRow(
                  label: '  · Base inicial',
                  value: summary.initialBase.toCop,
                  small: true,
                ),
                if (summary.totalIncreases > 0)
                  OverviewRow(
                    label: '  · Subidas de base',
                    value: summary.totalIncreases.toCop,
                    small: true,
                  ),
                if (summary.totalDecreases > 0)
                  OverviewRow(
                    label: '  · Descargas a caja',
                    value: '-${summary.totalDecreases.toCop}',
                    small: true,
                  ),
                if (summary.totalLiquorDebt > 0)
                  OverviewRow(
                    label: '  · Licores despachados',
                    value: summary.totalLiquorDebt.toCop,
                    color: AppColors.statusPurple,
                    small: true,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(border: divider),
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              children: [
                OverviewRow(
                  label: 'Efectivo Esperado en Mano',
                  value: summary.expectedCashInHand.toCop,
                  color: summary.expectedCashInHand >= 0
                      ? AppColors.statusGreen
                      : AppColors.statusRed,
                  bold: true,
                ),
                OverviewRow(
                  label: '  · Saldo disponible billetera',
                  value: summary.availableBalance.toCop,
                  small: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

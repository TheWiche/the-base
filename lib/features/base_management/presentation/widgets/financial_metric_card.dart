import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_dimensions.dart';

class FinancialMetricCard extends StatelessWidget {
  const FinancialMetricCard({
    super.key,
    required this.label,
    required this.amount,
    required this.accentColor,
    required this.icon,
    this.isHero = false,
    this.subtitle,
  });

  final String label;
  final int amount;
  final Color accentColor;
  final IconData icon;

  /// Se conserva por compatibilidad: la PWA usa un único tamaño.
  final bool isHero;

  /// Optional supporting text below the amount.
  final String? subtitle;

  /// Igual al MetricCard de la PWA: padding 14, radio 16, icono 16 sin caja.
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, color: accentColor, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    height: 1.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            amount.toCop,
            style: TextStyle(
              fontFamily: 'SpaceMono',
              fontSize: 18,
              fontWeight: FontWeight.w700,
              height: 1.5,
              color: accentColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 11,
                fontWeight: FontWeight.w600,
                height: 1.375,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Compact two-column row of metric cards. Used in the secondary metrics section.
class MetricCardRow extends StatelessWidget {
  const MetricCardRow({
    super.key,
    required this.left,
    required this.right,
  });

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: left),
        const SizedBox(width: AppDimensions.space12),
        Expanded(child: right),
      ],
    );
  }
}

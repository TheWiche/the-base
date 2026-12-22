import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/radar_calc.dart';
import 'radar_style.dart';

/// Running total of what the waiter is about to pick up. Nothing here is saved
/// (`CalcBar` de la PWA).
class CalcBar extends StatelessWidget {
  const CalcBar({
    super.key,
    required this.summary,
    required this.pendingTotal,
    required this.onSelectAll,
    required this.onClear,
  });

  final SelectionSummary summary;
  final int pendingTotal;
  final VoidCallback onSelectAll;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final showTables = summary.byTable.length > 1;

    Widget action(String label, VoidCallback? onTap, {IconData? icon}) => Opacity(
          opacity: onTap == null ? 0.4 : 1,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: scheme.outline),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 14, color: scheme.onSurface),
                    const SizedBox(width: 4),
                  ],
                  Text(label, style: radarText(13, FontWeight.w700, scheme.onSurface)),
                ],
              ),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outline)),
        boxShadow: const [
          BoxShadow(color: Color(0x1F000000), blurRadius: 14, offset: Offset(0, -4)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SELECCIONADO · ${summary.units} '
                      '${summary.units == 1 ? 'UNIDAD' : 'UNIDADES'}',
                      style: radarText(11, FontWeight.w900, scheme.onSurfaceVariant, spacing: 0.6),
                    ),
                    Text(
                      summary.total.toCop,
                      style: radarText(26, FontWeight.w900, AppColors.primary, height: 1.15),
                    ),
                  ],
                ),
              ),
              action('Todo', onSelectAll),
              const SizedBox(width: 8),
              action('Limpiar', summary.units == 0 ? null : onClear, icon: LucideIcons.x),
            ],
          ),
          if (showTables) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in summary.byTable)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: '${radarTableInline(t.tableNumber, t.tableApodo)} '),
                          TextSpan(
                            text: t.total.toCop,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                      style: radarText(12, FontWeight.w700, scheme.onSurface),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'Todo lo pendiente: ${pendingTotal.toCop}',
            style: radarText(12, FontWeight.w600, scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

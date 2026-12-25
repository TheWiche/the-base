import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../bar_link/presentation/widgets/bar_chips.dart';
import '../../../orders/domain/entities/order_item_entity.dart';
import '../../domain/entities/radar_bar_batch.dart';
import '../../domain/radar_calc.dart';
import 'radar_style.dart';

/// What the "Calcular" mode adds to a bar card.
class BarCardCalc {
  const BarCardCalc({
    required this.selectedUnits,
    required this.onToggle,
    required this.onSetUnits,
  });

  /// Units of this product currently counted.
  final int selectedUnits;
  final VoidCallback onToggle;
  final void Function(int units) onSetUnits;
}

/// One product waiting at the bar (`BarProductCard` de la PWA): the big number is
/// what the waiter has to pick up. A tap opens the per-table sheet, or counts the
/// product while calculating.
class BarProductCard extends StatelessWidget {
  const BarProductCard({
    super.key,
    required this.batch,
    required this.onOpen,
    this.calc,
    this.readyItemIds = const {},
    this.outItemIds = const {},
  });

  final RadarBarBatch batch;

  /// Lines the bar already prepared, and lines it cannot prepare.
  final Set<int> readyItemIds;
  final Set<int> outItemIds;
  final VoidCallback onOpen;
  final BarCardCalc? calc;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final urgency = batch.urgency;
    final uCol = radarUrgencyColor(urgency);
    final mins = batch.elapsedMinutes;
    final selected = (calc?.selectedUnits ?? 0) > 0;
    final critical = urgency == RadarUrgency.critical;
    final tables = batch.tableDestinations.map((d) => 'M${d.tableNumber}').join(' · ');
    final value = batch.items.fold<int>(0, (sum, ri) => sum + lineValue(ri));
    final readyUnits = batch.items
        .where((ri) => readyItemIds.contains(ri.item.id))
        .fold<int>(0, (sum, ri) => sum + ri.item.quantity);

    final background = selected
        ? AppColors.primary.withValues(alpha: 0.14)
        : critical
            ? radarTintedBackground(context, const Color(0xFFEF4444), 0.06)
            : scheme.surface;

    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: calc != null ? calc!.onToggle : onOpen,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? AppColors.primary
                  : urgency == RadarUrgency.normal
                      ? scheme.outline
                      : uCol,
              width: selected || critical ? 2 : 1,
            ),
            boxShadow: const [
              BoxShadow(color: AppColors.paperShadow, blurRadius: 8, offset: Offset(0, 2)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${batch.totalQuantity}',
                    style: radarText(30, FontWeight.w900, scheme.onSurface, height: 1),
                  ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      mins < 1 ? 'Ahora' : '${mins}m',
                      style: radarText(11, FontWeight.w900, uCol, height: 1.2),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                batch.productName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: radarText(13, FontWeight.w800, scheme.onSurface, height: 1.2),
              ),
              if (batch.note != null && batch.note!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  '↳ ${batch.note}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: radarText(11.5, FontWeight.w600, AppColors.primaryDark,
                      height: 1.2, italic: true),
                ),
              ],
              if (batch.items.any((ri) => outItemIds.contains(ri.item.id))) ...[
                const SizedBox(height: 4),
                const OutChip(),
              ],
              if (readyUnits > 0) ...[
                const SizedBox(height: 4),
                ReadyChip(
                  label: readyUnits == batch.totalQuantity
                      ? 'Listo'
                      : '$readyUnits ${readyUnits == 1 ? 'listo' : 'listos'}',
                ),
              ],
              const SizedBox(height: 6),
              Text(
                tables,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: radarText(11, FontWeight.w700, scheme.onSurfaceVariant, height: 1.2),
              ),
              if (calc != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.only(top: 6),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: scheme.outline)),
                  ),
                  child: selected
                      ? _CalcStepper(calc: calc!, total: batch.totalQuantity)
                      : SizedBox(
                          width: double.infinity,
                          child: Text(
                            value.toCop,
                            textAlign: TextAlign.center,
                            style: radarText(12, FontWeight.w700, scheme.onSurfaceVariant),
                          ),
                        ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CalcStepper extends StatelessWidget {
  const _CalcStepper({required this.calc, required this.total});

  final BarCardCalc calc;
  final int total;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        RadarRoundButton(
          icon: LucideIcons.minus,
          label: 'Contar una menos',
          onTap: () => calc.onSetUnits(calc.selectedUnits - 1),
        ),
        Text(
          '${calc.selectedUnits}/$total',
          style: radarText(13, FontWeight.w900, scheme.onSurface),
        ),
        RadarRoundButton(
          icon: LucideIcons.plus,
          label: 'Contar una más',
          onTap: calc.selectedUnits >= total ? null : () => calc.onSetUnits(calc.selectedUnits + 1),
        ),
      ],
    );
  }
}

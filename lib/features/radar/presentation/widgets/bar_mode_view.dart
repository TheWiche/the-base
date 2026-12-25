import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/settings/category_icon_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../bar_link/presentation/providers/bar_link_provider.dart';
import '../../domain/entities/radar_bar_batch.dart';
import '../../domain/radar_calc.dart';
import '../providers/radar_providers.dart';
import 'bar_product_card.dart';
import 'radar_style.dart';

/// Vista "Barra" (`RadarScreen` en modo barra de la PWA): lo pendiente agrupado por
/// categoría del menú, con una tarjeta pequeña por producto. Tocar una tarjeta abre
/// la hoja para entregar por mesa o todo junto; en modo Calcular la cuenta.
class BarModeView extends ConsumerWidget {
  const BarModeView({
    super.key,
    required this.groups,
    required this.onOpenBatch,
    this.calcOn = false,
    this.selectedUnits,
    this.onToggleBatch,
    this.onSetBatchUnits,
    this.bottomPadding = 96,
  });

  final List<RadarCategoryGroup> groups;
  final void Function(RadarBarBatch batch) onOpenBatch;

  final bool calcOn;
  final int Function(RadarBarBatch batch)? selectedUnits;
  final void Function(RadarBarBatch batch)? onToggleBatch;
  final void Function(RadarBarBatch batch, int units)? onSetBatchUnits;
  final double bottomPadding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Reconstrucción periódica con el reloj (minutos transcurridos).
    ref.watch(radarClockProvider);
    final icons = ref.watch(categoryIconsProvider);
    final link = ref.watch(barLinkProvider);
    final scheme = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final inner = constraints.maxWidth - 32;
        final columns = constraints.maxWidth >= 420 ? 3 : 2;
        final cardWidth = (inner - gap * (columns - 1)) / columns;

        return ListView.separated(
          padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPadding),
          itemCount: groups.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final group = groups[index];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Icon(
                        categoryIconFor(icons, group.category),
                        size: 15,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          group.category.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              radarText(12, FontWeight.w900, scheme.onSurfaceVariant, spacing: 0.8),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '· ${group.units}',
                        style: radarText(12, FontWeight.w700, scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final batch in group.batches)
                      SizedBox(
                        width: cardWidth,
                        child: BarProductCard(
                          key: ValueKey('${batch.productName.toLowerCase()}|${batch.note ?? ''}'),
                          batch: batch,
                          readyItemIds: link.readyItemIds,
                          outItemIds: link.outItemIds,
                          onOpen: () => onOpenBatch(batch),
                          calc: calcOn
                              ? BarCardCalc(
                                  selectedUnits: selectedUnits?.call(batch) ?? 0,
                                  onToggle: () => onToggleBatch?.call(batch),
                                  onSetUnits: (units) => onSetBatchUnits?.call(batch, units),
                                )
                              : null,
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }
}

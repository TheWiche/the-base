import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/theme/app_colors.dart';
import '../../../orders/domain/entities/order_item_entity.dart';
import '../../domain/entities/radar_bar_batch.dart';
import '../providers/radar_providers.dart';
import 'radar_style.dart';

/// Vista consolidada "Modo Barra" (`BarBatchCard` de la PWA).
///
/// Agrupa los ítems pendientes de todas las mesas por producto y nota:
/// 1. Total consolidado grande (`[4x] Michelada Póker`).
/// 2. Desglose por mesa (toca una mesa para despacharla).
/// 3. "Completar Todo" despacha el lote entero.
class BarModeView extends ConsumerWidget {
  const BarModeView({
    super.key,
    required this.batches,
    required this.onDeliverBatch,
    required this.onDeliverSubBatch,
  });

  final List<RadarBarBatch> batches;
  final void Function(List<int> itemIds) onDeliverBatch;
  final void Function(List<int> itemIds) onDeliverSubBatch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Reconstrucción periódica con el reloj (minutos transcurridos).
    ref.watch(radarClockProvider);

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: batches.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final batch = batches[index];
        return _BarBatchCard(
          key: ValueKey(
            'batch_${batch.productName}_${batch.note}_${batch.totalQuantity}',
          ),
          batch: batch,
          onDeliverAll: () {
            HapticFeedback.heavyImpact();
            onDeliverBatch(batch.allItemIds);
          },
          onDeliverSubBatch: (ids) {
            HapticFeedback.mediumImpact();
            onDeliverSubBatch(ids);
          },
        );
      },
    );
  }
}

class _BarBatchCard extends StatelessWidget {
  const _BarBatchCard({
    super.key,
    required this.batch,
    required this.onDeliverAll,
    required this.onDeliverSubBatch,
  });

  final RadarBarBatch batch;
  final VoidCallback onDeliverAll;
  final void Function(List<int> itemIds) onDeliverSubBatch;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final urgency = batch.urgency;
    final uCol = radarUrgencyColor(urgency);
    final mins = batch.elapsedMinutes;

    final background = switch (urgency) {
      RadarUrgency.critical =>
        radarTintedBackground(context, const Color(0xFFEF4444), 0.06),
      RadarUrgency.warning =>
        radarTintedBackground(context, const Color(0xFFD97706), 0.05),
      RadarUrgency.normal => scheme.surface,
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: urgency != RadarUrgency.normal ? uCol : scheme.outline,
          width: urgency == RadarUrgency.critical ? 1.8 : 1,
        ),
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 2,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Text(
                  '[${batch.totalQuantity}x]',
                  style: radarText(17, FontWeight.w900, Colors.white),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      batch.productName,
                      style: radarText(17, FontWeight.w800, scheme.onSurface,
                          height: 1.25),
                    ),
                    if (batch.note != null && batch.note!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '↳ ${batch.note}',
                            style: radarText(12.5, FontWeight.w600,
                                AppColors.primaryDark,
                                italic: true),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: uCol.withValues(alpha: 0.094),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: uCol.withValues(alpha: 0.4)),
                ),
                child: Text(
                  mins < 1 ? 'Ahora' : '${mins}m',
                  style: radarText(11, FontWeight.w900, uCol),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.only(top: 10),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: scheme.outline)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.utensilsCrossed,
                        size: 14, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Destinos por mesa (toca para despachar mesa):',
                        style: radarText(
                            12, FontWeight.w600, scheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final sub in batch.tableDestinations)
                      _TableDestinationChip(
                        sub: sub,
                        onTap: () => onDeliverSubBatch(sub.itemIds),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          RadarWideButton(
            label: 'Completar Todo (${batch.totalQuantity})',
            onTap: onDeliverAll,
          ),
        ],
      ),
    );
  }
}

class _TableDestinationChip extends StatelessWidget {
  const _TableDestinationChip({required this.sub, required this.onTap});

  final RadarBarSubBatch sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.outline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${radarTableInline(sub.tableNumber, sub.tableApodo)}: ',
                  ),
                  TextSpan(
                    text: '${sub.quantity}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
              style: radarText(12.5, FontWeight.w700, scheme.onSurface),
            ),
            const SizedBox(width: 6),
            const Icon(LucideIcons.check, size: 14, color: AppColors.statusGreen),
          ],
        ),
      ),
    );
  }
}

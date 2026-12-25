import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/theme/app_colors.dart';
import '../../../bar_link/presentation/providers/bar_link_provider.dart';
import '../../../bar_link/presentation/widgets/bar_chips.dart';
import '../../domain/entities/radar_bar_batch.dart';
import 'radar_style.dart';

/// How a product at the bar splits across tables, with delivery per table or all
/// at once (`BarBatchSheet` de la PWA).
class BarBatchSheet extends ConsumerWidget {
  const BarBatchSheet({
    super.key,
    required this.batch,
    required this.onDeliver,
  });

  final RadarBarBatch batch;
  final void Function(List<int> itemIds) onDeliver;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final link = ref.watch(barLinkProvider);
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${batch.totalQuantity}× ${batch.productName}',
                      style: radarText(17, FontWeight.w800, scheme.onSurface),
                    ),
                    if (batch.note != null && batch.note!.isNotEmpty)
                      Text(
                        '↳ ${batch.note}',
                        style: radarText(13, FontWeight.w600, AppColors.primaryDark, italic: true),
                      ),
                  ],
                ),
              ),
              InkWell(
                onTap: () => Navigator.of(context).pop(),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(LucideIcons.x, size: 20, color: scheme.onSurface),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final sub in batch.tableDestinations)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: scheme.outline),
                ),
                child: Row(
                  children: [
                    Container(
                      constraints: const BoxConstraints(minWidth: 36),
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${sub.quantity}',
                        style: radarText(16, FontWeight.w900, Colors.white, height: 1.1),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            radarTableInline(sub.tableNumber, sub.tableApodo),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: radarText(14, FontWeight.w700, scheme.onSurface),
                          ),
                          Wrap(
                            spacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Hace ${DateTime.now().difference(sub.oldestOrderedAt).inMinutes}m',
                                style: radarText(12, FontWeight.w400, scheme.onSurfaceVariant),
                              ),
                              if (sub.itemIds.every(link.readyItemIds.contains)) const ReadyChip(),
                              if (sub.itemIds.any(link.outItemIds.contains)) const OutChip(),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Material(
                      color: AppColors.statusGreen,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        onTap: () => onDeliver(sub.itemIds),
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: SizedBox(
                            height: 40,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(LucideIcons.check, size: 16, color: Colors.white),
                                const SizedBox(width: 6),
                                Text(
                                  'Entregar',
                                  style: radarText(13, FontWeight.w800, Colors.white),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (batch.tableDestinations.length > 1) ...[
            const SizedBox(height: 4),
            RadarWideButton(
              label: 'Entregar todo (${batch.totalQuantity})',
              onTap: () => onDeliver(batch.allItemIds),
            ),
          ],
        ],
      ),
    );
  }
}

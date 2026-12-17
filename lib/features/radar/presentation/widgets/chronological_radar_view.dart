import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/theme/app_colors.dart';
import '../../../orders/domain/entities/order_item_entity.dart';
import '../../../orders/domain/entities/pending_radar_item.dart';
import '../providers/radar_providers.dart';
import 'radar_style.dart';

/// Vista "Cronológico" del Radar (`ChronoRow` de la PWA): todos los ítems
/// pendientes por tiempo de llegada (el más antiguo primero).
class ChronologicalRadarView extends ConsumerWidget {
  const ChronologicalRadarView({
    super.key,
    required this.items,
    required this.onDelivered,
  });

  final List<PendingRadarItem> items;
  final void Function(int itemId) onDelivered;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(radarClockProvider);

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final radarItem = items[index];
        return _ChronoRow(
          key: ValueKey('chrono_${radarItem.item.id}'),
          radarItem: radarItem,
          onDelivered: () {
            HapticFeedback.mediumImpact();
            onDelivered(radarItem.item.id);
          },
        );
      },
    );
  }
}

class _ChronoRow extends StatelessWidget {
  const _ChronoRow({
    super.key,
    required this.radarItem,
    required this.onDelivered,
  });

  final PendingRadarItem radarItem;
  final VoidCallback onDelivered;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final item = radarItem.item;
    final uCol = radarUrgencyColor(item.urgency);
    final critical = item.urgency == RadarUrgency.critical;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: critical ? uCol : scheme.outline,
          width: critical ? 1.8 : 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: AppColors.paperShadow,
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            padding: const EdgeInsets.symmetric(vertical: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: uCol.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: uCol.withValues(alpha: 0.4)),
            ),
            child: Text(
              '${item.elapsedMinutes}m',
              style: radarText(12, FontWeight.w900, uCol),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                context.push('/tables/${radarItem.tableSessionId}/orders');
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${item.quantity}× ${item.productName}',
                    style: radarText(15, FontWeight.w700, scheme.onSurface,
                        height: 1.35),
                  ),
                  if (item.note != null && item.note!.isNotEmpty)
                    Text(
                      '↳ ${item.note}',
                      style: radarText(12, FontWeight.w400, AppColors.primary,
                          italic: true),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      radarTableInline(radarItem.tableNumber, radarItem.tableApodo),
                      style: radarText(
                          12, FontWeight.w600, scheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Material(
            color: AppColors.statusGreen,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: onDelivered,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.check, size: 16, color: Colors.white),
                    const SizedBox(width: 6),
                    Text('Entregar',
                        style: radarText(13, FontWeight.w800, Colors.white)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

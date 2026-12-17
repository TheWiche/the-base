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

/// El Radar "Por Mesas" (`TableGroupCard` de la PWA): una tarjeta por mesa con
/// sus líneas pendientes, botón de entrega por línea y "Entregar todo".
///
/// También dispara una vibración fuerte, UNA sola vez por ítem, cuando este
/// cruza a urgencia crítica (10+ min). Se trackean los ids ya alertados para no
/// repetir en cada tick del reloj de 30s.
class GroupedTableView extends ConsumerStatefulWidget {
  const GroupedTableView({
    super.key,
    required this.groups,
    required this.onDelivered,
    required this.onDeliverAll,
  });

  final List<RadarTableGroup> groups;
  final void Function(int itemId) onDelivered;
  final void Function(int sessionId) onDeliverAll;

  @override
  ConsumerState<GroupedTableView> createState() => _GroupedTableViewState();
}

class _GroupedTableViewState extends ConsumerState<GroupedTableView> {
  final _alertedIds = <int>{};

  void _checkCriticalAlerts() {
    final presentIds = <int>{};
    var hasNewCritical = false;
    for (final group in widget.groups) {
      for (final radarItem in group.items) {
        final id = radarItem.item.id;
        presentIds.add(id);
        if (radarItem.item.urgency == RadarUrgency.critical &&
            _alertedIds.add(id)) {
          hasNewCritical = true;
        }
      }
    }
    // Olvida ids que ya no están pendientes (entregados/cancelados).
    _alertedIds.retainWhere(presentIds.contains);
    if (hasNewCritical) HapticFeedback.heavyImpact();
  }

  @override
  Widget build(BuildContext context) {
    // Tick de 30s para mantener frescos los minutos transcurridos.
    ref.watch(radarClockProvider);

    // Se evalúa después del frame — build() debe permanecer libre de efectos.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkCriticalAlerts();
    });

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: widget.groups.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) => _TableGroupCard(
        group: widget.groups[index],
        onDelivered: widget.onDelivered,
        onDeliverAll: widget.onDeliverAll,
      ),
    );
  }
}

class _TableGroupCard extends StatelessWidget {
  const _TableGroupCard({
    required this.group,
    required this.onDelivered,
    required this.onDeliverAll,
  });

  final RadarTableGroup group;
  final void Function(int itemId) onDelivered;
  final void Function(int sessionId) onDeliverAll;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sessionId = group.tableSessionId;
    final oldest = group.items
        .map((i) => i.item.elapsedMinutes)
        .fold(0, (a, b) => a > b ? a : b);
    final apodo = group.tableApodo?.trim();
    final hasApodo = apodo != null && apodo.isNotEmpty;

    Widget mesaBadge(double fontSize, EdgeInsets padding, double radius) =>
        Container(
          padding: padding,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
          ),
          child: Text(
            'MESA ${group.tableNumber}',
            style: radarText(fontSize, FontWeight.w900, AppColors.primary),
          ),
        );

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
          // ── Encabezado (tocar para ir a la cuenta de la mesa) ──────────
          InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              context.push('/tables/$sessionId/orders');
            },
            child: Row(
              children: [
                if (hasApodo) ...[
                  Flexible(
                    child: Text(
                      apodo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: radarText(16, FontWeight.w900, scheme.onSurface),
                    ),
                  ),
                  const SizedBox(width: 8),
                  mesaBadge(
                      11,
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      8),
                ] else
                  mesaBadge(
                      13,
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      8),
                const Spacer(),
                Text(
                  'Hace ${oldest}m',
                  style: radarText(
                      12, FontWeight.w900, radarMinutesColor(oldest)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // ── Líneas pendientes ──────────────────────────────────────────
          for (var i = 0; i < group.items.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: scheme.outline),
            _GroupLine(
              key: ValueKey(group.items[i].item.id),
              item: group.items[i].item,
              onDelivered: () {
                HapticFeedback.mediumImpact();
                onDelivered(group.items[i].item.id);
              },
            ),
          ],
          const SizedBox(height: 12),

          RadarWideButton(
            label: 'Entregar todo (${group.items.length})',
            onTap: () {
              HapticFeedback.heavyImpact();
              onDeliverAll(sessionId);
            },
          ),
        ],
      ),
    );
  }
}

class _GroupLine extends StatelessWidget {
  const _GroupLine({super.key, required this.item, required this.onDelivered});

  final OrderItemEntity item;
  final VoidCallback onDelivered;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final uCol = radarUrgencyColor(item.urgency);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          RadarMinutesPill(text: '${item.elapsedMinutes}m', color: uCol),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item.quantity}× ${item.productName}',
                  style: radarText(14, FontWeight.w700, scheme.onSurface),
                ),
                if (item.note != null && item.note!.isNotEmpty)
                  Text(
                    '↳ ${item.note}',
                    style: radarText(12, FontWeight.w400, AppColors.primary,
                        italic: true),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Tooltip(
            message: 'Entregar',
            child: Material(
              color: AppColors.statusGreen,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                onTap: onDelivered,
                borderRadius: BorderRadius.circular(12),
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(LucideIcons.check, size: 17, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

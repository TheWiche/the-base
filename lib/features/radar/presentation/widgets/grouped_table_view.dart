import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../bar_link/presentation/providers/bar_link_provider.dart';
import '../../../bar_link/presentation/widgets/bar_chips.dart';
import '../../../orders/domain/entities/order_item_entity.dart';
import '../../../orders/domain/entities/pending_radar_item.dart';
import '../../domain/radar_calc.dart';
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
    this.calc,
    this.bottomPadding = 96,
  });

  final List<RadarTableGroup> groups;
  final void Function(int itemId) onDelivered;
  final void Function(int sessionId) onDeliverAll;

  /// Non-null while calculating: rows are picked instead of delivered.
  final TableCalc? calc;
  final double bottomPadding;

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
        if (radarItem.item.urgency == RadarUrgency.critical && _alertedIds.add(id)) {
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
    final link = ref.watch(barLinkProvider);

    // Se evalúa después del frame — build() debe permanecer libre de efectos.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkCriticalAlerts();
    });

    return ListView.separated(
      padding: EdgeInsets.fromLTRB(16, 8, 16, widget.bottomPadding),
      itemCount: widget.groups.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) => _TableGroupCard(
        group: widget.groups[index],
        link: link,
        onDelivered: widget.onDelivered,
        onDeliverAll: widget.onDeliverAll,
        calc: widget.calc,
      ),
    );
  }
}

/// While calculating, rows are picked instead of delivered.
class TableCalc {
  const TableCalc({
    required this.selection,
    required this.onToggleItem,
    required this.onSetUnits,
    required this.onToggleTable,
  });

  final RadarSelection selection;
  final void Function(int id, int quantity) onToggleItem;
  final void Function(int id, int units) onSetUnits;
  final void Function(RadarTableGroup group) onToggleTable;
}

class _TableGroupCard extends StatelessWidget {
  const _TableGroupCard({
    required this.group,
    required this.link,
    required this.onDelivered,
    required this.onDeliverAll,
    this.calc,
  });

  final RadarTableGroup group;
  final BarLinkState link;
  final void Function(int itemId) onDelivered;
  final void Function(int sessionId) onDeliverAll;
  final TableCalc? calc;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sessionId = group.tableSessionId;
    final oldest = group.items.map((i) => i.item.elapsedMinutes).fold(0, (a, b) => a > b ? a : b);
    final apodo = group.tableApodo?.trim();
    final hasApodo = apodo != null && apodo.isNotEmpty;

    Widget mesaBadge(double fontSize, EdgeInsets padding, double radius) => Container(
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
                  mesaBadge(11, const EdgeInsets.symmetric(horizontal: 8, vertical: 2), 8),
                ] else
                  mesaBadge(13, const EdgeInsets.symmetric(horizontal: 10, vertical: 4), 8),
                const Spacer(),
                if (group.items.every((ri) => link.readyItemIds.contains(ri.item.id))) ...[
                  const ReadyChip(label: 'Todo listo'),
                  const SizedBox(width: 8),
                ],
                Text(
                  'Hace ${oldest}m',
                  style: radarText(12, FontWeight.w900, radarMinutesColor(oldest)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          if (calc != null) ...[
            InkWell(
              onTap: () => calc!.onToggleTable(group),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.primary),
                ),
                child: Text(
                  'Contar toda la mesa · ${pendingValue(group.items).toCop}',
                  style: radarText(13, FontWeight.w700, AppColors.primary),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],

          // ── Líneas pendientes ──────────────────────────────────────────
          for (var i = 0; i < group.items.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: scheme.outline),
            _GroupLine(
              key: ValueKey(group.items[i].item.id),
              radarItem: group.items[i],
              link: link,
              calc: calc,
              onDelivered: () {
                HapticFeedback.mediumImpact();
                onDelivered(group.items[i].item.id);
              },
            ),
          ],
          if (calc == null) ...[
            const SizedBox(height: 12),
            RadarWideButton(
              label: 'Entregar todo (${group.items.length})',
              onTap: () {
                HapticFeedback.heavyImpact();
                onDeliverAll(sessionId);
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _GroupLine extends StatelessWidget {
  const _GroupLine({
    super.key,
    required this.radarItem,
    required this.link,
    required this.onDelivered,
    this.calc,
  });

  final PendingRadarItem radarItem;
  final BarLinkState link;
  final VoidCallback onDelivered;
  final TableCalc? calc;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final item = radarItem.item;
    final uCol = radarUrgencyColor(item.urgency);
    final requested = calc?.selection[item.id] ?? 0;
    final picked = requested < item.quantity ? requested : item.quantity;

    final row = Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: picked > 0 ? AppColors.primary.withValues(alpha: 0.12) : null,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          RadarMinutesPill(text: '${item.elapsedMinutes}m', color: uCol),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${item.quantity}× ${item.productName}',
                      style: radarText(14, FontWeight.w700, scheme.onSurface),
                    ),
                    if (link.readyItemIds.contains(item.id)) const ReadyChip(),
                    if (link.outItemIds.contains(item.id)) const OutChip(),
                  ],
                ),
                if (link.isLinked && item.toBar != true)
                  Text(
                    'Solo anotado: no se pidió a la barra',
                    style: radarText(11, FontWeight.w700, scheme.onSurfaceVariant),
                  ),
                if (item.note != null && item.note!.isNotEmpty)
                  Text(
                    '↳ ${item.note}',
                    style: radarText(12, FontWeight.w400, AppColors.primary, italic: true),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (calc == null)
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
            )
          else if (picked == 0)
            Text(
              lineValue(radarItem).toCop,
              style: radarText(12.5, FontWeight.w700, scheme.onSurfaceVariant),
            )
          else
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                RadarRoundButton(
                  icon: LucideIcons.minus,
                  label: 'Contar una menos',
                  onTap: () => calc!.onSetUnits(item.id, picked - 1),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 32),
                  child: Text(
                    '$picked/${item.quantity}',
                    textAlign: TextAlign.center,
                    style: radarText(13, FontWeight.w900, scheme.onSurface),
                  ),
                ),
                RadarRoundButton(
                  icon: LucideIcons.plus,
                  label: 'Contar una más',
                  onTap:
                      picked >= item.quantity ? null : () => calc!.onSetUnits(item.id, picked + 1),
                ),
              ],
            ),
        ],
      ),
    );

    if (calc == null) return row;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => calc!.onToggleItem(item.id, item.quantity),
      child: row,
    );
  }
}

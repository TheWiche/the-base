import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../payments/presentation/providers/payment_providers.dart';
import '../../domain/entities/table_session_entity.dart';
import '../providers/tables_view_mode_provider.dart';
import 'table_card.dart';
import 'table_style.dart';
import 'tables_buttons.dart';

enum TablesTableFilter { all, open, partiallyPaid }

class TablesContent extends ConsumerWidget {
  const TablesContent({
    super.key,
    required this.sessions,
    required this.filtered,
    required this.filter,
    required this.mode,
    required this.onFilter,
    required this.onTap,
    required this.onDelete,
  });

  final List<TableSessionEntity> sessions;
  final List<TableSessionEntity> filtered;
  final TablesTableFilter filter;
  final TablesViewMode mode;
  final ValueChanged<TablesTableFilter> onFilter;
  final void Function(TableSessionEntity) onTap;
  final void Function(TableSessionEntity) onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final totalPending = ref.watch(totalPendingInTablesProvider);
    final openCount = sessions.where((s) => s.status == TableStatus.open).length;
    final partialCount = sessions.where((s) => s.status == TableStatus.partiallyPaid).length;

    Widget cardFor(TableSessionEntity s) => TablesTableCard(
          key: ValueKey(s.id),
          session: s,
          mode: mode,
          onTap: () => onTap(s),
          onDelete: () => onDelete(s),
        );

    final Widget list;
    if (filtered.isEmpty) {
      list = Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: Text(
            'No hay mesas con este filtro.',
            style: tablesNunito(size: 14, color: scheme.onSurfaceVariant),
          ),
        ),
      );
    } else {
      switch (mode) {
        case TablesViewMode.cards:
          list = Column(
            children: [
              for (var i = 0; i < filtered.length; i += 2) ...[
                if (i > 0) const SizedBox(height: 12),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: cardFor(filtered[i])),
                      const SizedBox(width: 12),
                      Expanded(
                        child: i + 1 < filtered.length
                            ? cardFor(filtered[i + 1])
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          );
        case TablesViewMode.list:
          list = Column(
            children: [
              for (var i = 0; i < filtered.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                cardFor(filtered[i]),
              ],
            ],
          );
        case TablesViewMode.compact:
          list = Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < filtered.length; i++) ...[
                  if (i > 0) Divider(height: 1, thickness: 1, color: scheme.outline),
                  cardFor(filtered[i]),
                ],
              ],
            ),
          );
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        // TOTAL EN MESAS
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.statusOrange.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.statusOrange.withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'TOTAL EN MESAS',
                style: tablesNunito(
                  size: 12,
                  weight: FontWeight.w900,
                  letterSpacing: 0.6,
                  height: 1.33,
                  color: AppColors.statusOrange,
                ),
              ),
              Text(
                totalPending.toCop,
                style: tablesNunito(
                  size: 18,
                  weight: FontWeight.w900,
                  height: 1.55,
                  tabular: true,
                  color: AppColors.statusOrange,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Filtros
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            children: [
              TablesFilterChip(
                label: 'TODAS',
                color: scheme.onSurface,
                selected: filter == TablesTableFilter.all,
                onTap: () => onFilter(TablesTableFilter.all),
              ),
              const SizedBox(width: 8),
              TablesFilterChip(
                label: 'ABIERTAS ($openCount)',
                color: const Color(0xFF10B981),
                selected: filter == TablesTableFilter.open,
                onTap: () => onFilter(TablesTableFilter.open),
              ),
              const SizedBox(width: 8),
              TablesFilterChip(
                label: 'PAGO PARCIAL ($partialCount)',
                color: const Color(0xFFD97706),
                selected: filter == TablesTableFilter.partiallyPaid,
                onTap: () => onFilter(TablesTableFilter.partiallyPaid),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        list,
      ],
    );
  }
}

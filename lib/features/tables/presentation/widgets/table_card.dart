import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../orders/presentation/providers/order_providers.dart';
import '../../../payments/presentation/providers/payment_providers.dart';
import '../../domain/entities/table_session_entity.dart';
import '../providers/tables_view_mode_provider.dart';
import 'table_style.dart';

class TablesTableCard extends ConsumerWidget {
  const TablesTableCard({
    super.key,
    required this.session,
    required this.mode,
    required this.onTap,
    required this.onDelete,
  });

  final TableSessionEntity session;
  final TablesViewMode mode;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final items = ref.watch(tableOrderProvider(session.id)).valueOrNull ?? [];
    final unpaid = items.where((i) => !i.isCancelled && !i.isPaid);
    final fin = ref.watch(tableFinancialSummaryProvider(session.id));
    final unpaidTotal = unpaid.fold<int>(0, (s, i) => s + i.lineTotal);
    final total = fin.pendingBalance > 0 ? fin.pendingBalance : unpaidTotal;
    final itemCount = unpaid.fold<int>(0, (s, i) => s + i.quantity);

    final elapsed = tablesElapsedText(session.openedAt);
    final elapsedColor = tablesElapsedColor(scheme, session.openedAt);
    final statusColor = tablesStatusColor(session.status);
    final statusLabel = tablesStatusLabel(session.status);
    final apodo = session.cleanApodo;
    final name = session.title;
    final itemsText =
        itemCount == 0 ? 'sin pedidos' : '$itemCount ítem${itemCount == 1 ? '' : 's'}';
    final totalColor = total > 0 ? AppColors.primary : AppColors.statusGreen;
    final canDelete = itemCount == 0;
    final badgeBg = (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black)
        .withValues(alpha: 0.07);

    Widget deleteButton({
      required double size,
      required double icon,
      required Alignment alignment,
      required EdgeInsets margin,
    }) {
      if (!canDelete) return const SizedBox.shrink();
      return Positioned.fill(
        child: Align(
          alignment: alignment,
          child: Padding(
            padding: margin,
            child: Opacity(
              opacity: 0.7,
              child: Tooltip(
                message: 'Eliminar mesa vacía',
                child: InkWell(
                  onTap: onDelete,
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: size,
                    height: size,
                    child: Icon(LucideIcons.trash2, size: icon, color: AppColors.statusRed),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget badge() => Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: BoxDecoration(
            color: badgeBg,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            'MESA ${session.tableNumber}',
            style: tablesNunito(
              size: 11,
              weight: FontWeight.w900,
              letterSpacing: 0.3,
              height: 1.45,
              color: scheme.onSurfaceVariant,
            ),
          ),
        );

    // ── Compacta ────────────────────────────────────────────────────────────
    if (mode == TablesViewMode.compact) {
      return Stack(
        children: [
          InkWell(
            onTap: onTap,
            onLongPress: onDelete,
            child: Container(
              height: 54,
              padding: EdgeInsets.only(left: 12, right: canDelete ? 44 : 12),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tablesNunito(
                            size: 15,
                            weight: FontWeight.w900,
                            height: 1.25,
                            color: scheme.onSurface,
                          ),
                        ),
                        Text(
                          '${apodo != null ? 'Mesa ${session.tableNumber} · ' : ''}'
                          '$itemsText${session.status == TableStatus.partiallyPaid ? ' · parcial' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tablesNunito(
                            size: 11,
                            weight: FontWeight.w600,
                            height: 1.25,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        total.toCop,
                        style: tablesNunito(
                          size: 14,
                          weight: FontWeight.w800,
                          height: 1.25,
                          tabular: true,
                          color: totalColor,
                        ),
                      ),
                      Text(
                        elapsed,
                        style: tablesNunito(
                          size: 11,
                          weight: FontWeight.w700,
                          height: 1.25,
                          color: elapsedColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          deleteButton(
            size: 36,
            icon: 15,
            alignment: Alignment.centerRight,
            margin: const EdgeInsets.only(right: 4),
          ),
        ],
      );
    }

    final decoration = BoxDecoration(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: scheme.outline),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.05),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    );

    // ── Lista ───────────────────────────────────────────────────────────────
    if (mode == TablesViewMode.list) {
      return Container(
        decoration: decoration,
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 5,
              child: ColoredBox(color: statusColor),
            ),
            InkWell(
              onTap: onTap,
              onLongPress: onDelete,
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 12, canDelete ? 48 : 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: tablesNunito(
                              size: 19,
                              weight: FontWeight.w900,
                              height: 1.25,
                              color: scheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Wrap(
                            spacing: 6,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (apodo != null) badge(),
                              Text(
                                itemsText,
                                style: tablesNunito(
                                  size: 12,
                                  weight: FontWeight.w600,
                                  height: 1.33,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              Text(
                                '· $statusLabel',
                                style: tablesNunito(
                                  size: 10,
                                  weight: FontWeight.w800,
                                  letterSpacing: 0.5,
                                  height: 1.5,
                                  color: statusColor,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          total.toCop,
                          style: tablesNunito(
                            size: 19,
                            weight: FontWeight.w900,
                            height: 1.25,
                            tabular: true,
                            color: totalColor,
                          ),
                        ),
                        Text(
                          elapsed,
                          style: tablesNunito(
                            size: 12,
                            weight: FontWeight.w700,
                            height: 1.33,
                            color: elapsedColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            deleteButton(
              size: 36,
              icon: 16,
              alignment: Alignment.centerRight,
              margin: const EdgeInsets.only(right: 6),
            ),
          ],
        ),
      );
    }

    // ── Tarjetas (2 columnas): el apodo es el protagonista ──────────────────
    return Container(
      decoration: decoration,
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 5,
            child: ColoredBox(color: statusColor),
          ),
          InkWell(
            onTap: onTap,
            onLongPress: onDelete,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 132),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 20,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          apodo != null ? badge() : const SizedBox.shrink(),
                          Text(
                            elapsed,
                            style: tablesNunito(
                              size: 12,
                              weight: FontWeight.w700,
                              height: 1.33,
                              color: elapsedColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Text(
                        name,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: tablesNunito(
                          size: 19,
                          weight: FontWeight.w900,
                          height: 1.15,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            itemsText,
                            style: tablesNunito(
                              size: 12,
                              height: 1.33,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                total.toCop,
                                style: tablesNunito(
                                  size: 16,
                                  weight: FontWeight.w900,
                                  height: 1,
                                  tabular: true,
                                  color: totalColor,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 16,
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: statusColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            statusLabel,
                            style: tablesNunito(
                              size: 10,
                              weight: FontWeight.w800,
                              letterSpacing: 0.5,
                              height: 1.5,
                              color: statusColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          deleteButton(
            size: 32,
            icon: 14,
            alignment: Alignment.bottomRight,
            margin: const EdgeInsets.only(right: 6, bottom: 4),
          ),
        ],
      ),
    );
  }
}

// ── Estados vacíos ────────────────────────────────────────────────────────────

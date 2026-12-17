import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/errors/result.dart';
import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/services/table_counter_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/pwa_dialog.dart';
import '../../../dashboard/presentation/providers/dashboard_providers.dart';
import '../../../orders/presentation/providers/order_providers.dart';
import '../../../payments/presentation/providers/payment_providers.dart';
import '../../domain/entities/table_session_entity.dart';
import '../widgets/new_table_dialog.dart';

// ── Vista (tarjetas / lista / compacta) ───────────────────────────────────────

const String _kTablesViewModeKey = 'thebase_tables_view_mode';
const String _kTablesLegacyListKey = 'thebase_tables_list_mode';

enum TablesViewMode {
  cards('Tarjetas', LucideIcons.layoutGrid),
  list('Lista', LucideIcons.list),
  compact('Compacta', LucideIcons.rows3);

  const TablesViewMode(this.label, this.icon);
  final String label;
  final IconData icon;

  TablesViewMode get next =>
      TablesViewMode.values[(index + 1) % TablesViewMode.values.length];
}

final tablesViewModeProvider =
    StateNotifierProvider<TablesViewModeNotifier, TablesViewMode>((ref) {
  return TablesViewModeNotifier(ref.watch(sharedPreferencesProvider));
});

class TablesViewModeNotifier extends StateNotifier<TablesViewMode> {
  TablesViewModeNotifier(this._prefs) : super(_initial(_prefs));
  final SharedPreferences _prefs;

  static TablesViewMode _initial(SharedPreferences prefs) {
    final saved = prefs.getString(_kTablesViewModeKey);
    for (final m in TablesViewMode.values) {
      if (m.name == saved) return m;
    }
    // Instalaciones antiguas solo guardaban un booleano de lista.
    return (prefs.getBool(_kTablesLegacyListKey) ?? false)
        ? TablesViewMode.list
        : TablesViewMode.cards;
  }

  void cycle() {
    state = state.next;
    _prefs.setString(_kTablesViewModeKey, state.name);
    _prefs.setBool(_kTablesLegacyListKey, state == TablesViewMode.list);
  }
}

enum _TableFilter { all, open, partiallyPaid }

const _kStatusClosed = Color(0xFF6B6B6D);

TextStyle _nunito({
  required double size,
  FontWeight weight = FontWeight.w400,
  Color? color,
  double? height,
  double? letterSpacing,
  bool tabular = false,
}) =>
    TextStyle(
      fontFamily: 'Nunito',
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
    );

String _elapsedText(DateTime openedAt) {
  final mins = DateTime.now().difference(openedAt).inMinutes.clamp(0, 1 << 30);
  if (mins >= 60) {
    return '${mins ~/ 60}h ${(mins % 60).toString().padLeft(2, '0')}m';
  }
  return '${mins}m';
}

Color _elapsedColor(ColorScheme scheme, DateTime openedAt) {
  final mins = DateTime.now().difference(openedAt).inMinutes;
  if (mins >= 120) return AppColors.statusRed;
  if (mins >= 60) return AppColors.statusOrange;
  return scheme.onSurfaceVariant;
}

Color _statusColor(TableStatus s) => switch (s) {
      TableStatus.open => const Color(0xFF10B981),
      TableStatus.partiallyPaid => const Color(0xFFD97706),
      TableStatus.closed => _kStatusClosed,
    };

String _statusLabel(TableStatus s) => switch (s) {
      TableStatus.open => 'ABIERTA',
      TableStatus.partiallyPaid => 'PAGO PARCIAL',
      TableStatus.closed => 'CERRADA',
    };

/// Mesas activas. Replica la pantalla de la PWA: encabezado fijo con cambio de
/// vista / historial / menú, total en mesas, filtros y tres vistas.
class TablesScreen extends ConsumerStatefulWidget {
  const TablesScreen({super.key});

  @override
  ConsumerState<TablesScreen> createState() => _TablesScreenState();
}

class _TablesScreenState extends ConsumerState<TablesScreen> {
  Timer? _refreshTimer;
  _TableFilter _filter = _TableFilter.all;

  @override
  void initState() {
    super.initState();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 60),
      (_) {
        if (mounted) setState(() {});
      },
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  List<TableSessionEntity> _applyFilter(List<TableSessionEntity> sessions) {
    return switch (_filter) {
      _TableFilter.all => sessions,
      _TableFilter.open =>
        sessions.where((s) => s.status == TableStatus.open).toList(),
      _TableFilter.partiallyPaid =>
        sessions.where((s) => s.status == TableStatus.partiallyPaid).toList(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final walletAsync = ref.watch(enrichedWalletSummaryProvider);
    final hasShift = walletAsync.valueOrNull?.hasInitialBase ?? false;
    final sessionsAsync = ref.watch(activeSessionsProvider);
    final mode = ref.watch(tablesViewModeProvider);

    return Scaffold(
      body: Stack(
        children: [
          Column(
            children: [
              _PageHeader(
                title: 'Mesas',
                actions: [
                  _ViewModeButton(
                    mode: mode,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      ref.read(tablesViewModeProvider.notifier).cycle();
                    },
                  ),
                  _HeaderIconButton(
                    icon: LucideIcons.history,
                    tooltip: 'Historial de mesas',
                    onTap: () => context.push('/tables/historial'),
                  ),
                  _MenuButton(onTap: () => context.push('/products')),
                ],
              ),
              Expanded(
                child: !hasShift
                    ? const _NoShiftState()
                    : sessionsAsync.when(
                        loading: () => const Center(
                          child: SizedBox(
                            width: 32,
                            height: 32,
                            child: CircularProgressIndicator(
                              strokeWidth: 3,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        error: (e, _) => _ErrorBody(error: e),
                        data: (sessions) {
                          if (sessions.isEmpty) {
                            return _EmptyState(
                              onNewTable: _showNewTableDialog,
                            );
                          }
                          return _Content(
                            sessions: sessions,
                            filtered: _applyFilter(sessions),
                            filter: _filter,
                            mode: mode,
                            onFilter: (f) => setState(() => _filter = f),
                            onTap: (s) => context.push('/tables/${s.id}/orders'),
                            onDelete: _onTableDeleteRequest,
                          );
                        },
                      ),
              ),
            ],
          ),
          if (hasShift)
            Positioned(
              right: 16,
              bottom: 16,
              child: _NewTableButton(onTap: _showNewTableDialog),
            ),
        ],
      ),
    );
  }

  void _onTableDeleteRequest(TableSessionEntity session) {
    HapticFeedback.mediumImpact();
    _showDeleteTableDialog(session);
  }

  Future<void> _showDeleteTableDialog(TableSessionEntity session) async {
    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showPwaDialog<bool>(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.trash2, size: 40, color: AppColors.statusRed),
          const SizedBox(height: 16),
          Text(
            '¿Eliminar mesa?',
            style: _nunito(size: 18, weight: FontWeight.w700, color: scheme.onSurface),
          ),
          const SizedBox(height: 16),
          Text(
            '${session.cleanApodo != null ? '"${session.cleanApodo}" — ' : ''}Mesa ${session.tableNumber}'
            '\n\nSolo se pueden eliminar mesas sin ítems activos o pagados.',
            textAlign: TextAlign.center,
            style: _nunito(size: 14, height: 1.5, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  style: TextButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    foregroundColor: scheme.onSurfaceVariant,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text('Cancelar',
                      style: _nunito(size: 16, weight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    backgroundColor: AppColors.statusRed,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text('ELIMINAR',
                      style: _nunito(size: 16, weight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final result =
        await ref.read(orderRepositoryProvider).deleteSession(session.id);

    if (!mounted) return;

    if (result case Err(:final failure)) {
      AppToast.error(context, failure.message);
    } else {
      AppToast.success(context, '${session.title} eliminada.');
    }
  }

  Future<void> _showNewTableDialog() async {
    final counter = TableCounterService();

    // Vista previa del próximo número sin consumirlo todavía.
    final previewNumber = await counter.peekNextTableNumber();

    if (!mounted) return;

    showPwaDialog<void>(
      context: context,
      builder: (_) => NewTableDialog(
        tableNumber: previewNumber,
        onOpen: (apodo) async {
          // El contador se consume solo cuando el usuario confirma.
          final assignedNumber = await counter.nextTableNumber();
          final result = await ref
              .read(openTableUseCaseProvider)
              .call(tableNumber: assignedNumber, apodo: apodo);
          if (!mounted) return;
          if (result.isErr) {
            AppToast.error(context, (result as Err).failure.message);
          }
        },
      ),
    );
  }
}

// ── Encabezado (PageHeader de la PWA) ─────────────────────────────────────────

class _PageHeader extends StatelessWidget {
  const _PageHeader({required this.title, required this.actions});

  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final top = MediaQuery.of(context).padding.top;
    return Container(
      height: 60 + top,
      padding: EdgeInsets.fromLTRB(16, top, 16, 0),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        border: Border(bottom: BorderSide(color: scheme.outline)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _nunito(
                size: 18,
                weight: FontWeight.w800,
                height: 1.25,
                color: scheme.onSurface,
              ),
            ),
          ),
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            actions[i],
          ],
        ],
      ),
    );
  }
}

class _ViewModeButton extends StatelessWidget {
  const _ViewModeButton({required this.mode, required this.onTap});

  final TablesViewMode mode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: 'Vista: ${mode.label}. Toca para ${mode.next.label}',
      child: Material(
        color: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: scheme.outline),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: SizedBox(
            height: 36,
            child: Padding(
              padding: const EdgeInsets.only(left: 10, right: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(mode.icon, size: 16, color: scheme.onSurface),
                  const SizedBox(width: 6),
                  Text(
                    mode.label,
                    style: _nunito(
                      size: 12,
                      weight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(icon, size: 20, color: AppColors.primary),
        ),
      ),
    );
  }
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: 36,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.utensilsCrossed,
                    size: 16, color: AppColors.primary),
                const SizedBox(width: 6),
                Text(
                  'Menú',
                  style: _nunito(
                    size: 13,
                    weight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NewTableButton extends StatelessWidget {
  const _NewTableButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary,
      elevation: 6,
      shadowColor: Colors.black45,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: 50,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.utensilsCrossed,
                    size: 18, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  'Nueva Mesa',
                  style: _nunito(
                    size: 14,
                    weight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Contenido con mesas ───────────────────────────────────────────────────────

class _Content extends ConsumerWidget {
  const _Content({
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
  final _TableFilter filter;
  final TablesViewMode mode;
  final ValueChanged<_TableFilter> onFilter;
  final void Function(TableSessionEntity) onTap;
  final void Function(TableSessionEntity) onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final totalPending = ref.watch(totalPendingInTablesProvider);
    final openCount =
        sessions.where((s) => s.status == TableStatus.open).length;
    final partialCount =
        sessions.where((s) => s.status == TableStatus.partiallyPaid).length;

    Widget cardFor(TableSessionEntity s) => _TableCard(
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
            style: _nunito(size: 14, color: scheme.onSurfaceVariant),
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
              color: scheme.surface,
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
                style: _nunito(
                  size: 12,
                  weight: FontWeight.w900,
                  letterSpacing: 0.6,
                  height: 1.33,
                  color: AppColors.statusOrange,
                ),
              ),
              Text(
                totalPending.toCop,
                style: _nunito(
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
              _FilterChip(
                label: 'TODAS',
                color: scheme.onSurface,
                selected: filter == _TableFilter.all,
                onTap: () => onFilter(_TableFilter.all),
              ),
              const SizedBox(width: 8),
              _FilterChip(
                label: 'ABIERTAS ($openCount)',
                color: const Color(0xFF10B981),
                selected: filter == _TableFilter.open,
                onTap: () => onFilter(_TableFilter.open),
              ),
              const SizedBox(width: 8),
              _FilterChip(
                label: 'PAGO PARCIAL ($partialCount)',
                color: const Color(0xFFD97706),
                selected: filter == _TableFilter.partiallyPaid,
                onTap: () => onFilter(_TableFilter.partiallyPaid),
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

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? color : scheme.outline),
        ),
        child: Text(
          label,
          style: _nunito(
            size: 11,
            weight: FontWeight.w900,
            letterSpacing: 0.55,
            height: 1.45,
            color: selected ? color : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

// ── Tarjeta de mesa ───────────────────────────────────────────────────────────

class _TableCard extends ConsumerWidget {
  const _TableCard({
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

    final elapsed = _elapsedText(session.openedAt);
    final elapsedColor = _elapsedColor(scheme, session.openedAt);
    final statusColor = _statusColor(session.status);
    final statusLabel = _statusLabel(session.status);
    final apodo = session.cleanApodo;
    final name = session.title;
    final itemsText = itemCount == 0
        ? 'sin pedidos'
        : '$itemCount ítem${itemCount == 1 ? '' : 's'}';
    final totalColor = total > 0 ? AppColors.primary : AppColors.statusGreen;
    final canDelete = itemCount == 0;
    final badgeBg = (Theme.of(context).brightness == Brightness.dark
            ? Colors.white
            : Colors.black)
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
                    child: Icon(LucideIcons.trash2,
                        size: icon, color: AppColors.statusRed),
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
            style: _nunito(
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
                          style: _nunito(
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
                          style: _nunito(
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
                        style: _nunito(
                          size: 14,
                          weight: FontWeight.w800,
                          height: 1.25,
                          tabular: true,
                          color: totalColor,
                        ),
                      ),
                      Text(
                        elapsed,
                        style: _nunito(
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
      color: scheme.surface,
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
                            style: _nunito(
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
                                style: _nunito(
                                  size: 12,
                                  weight: FontWeight.w600,
                                  height: 1.33,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              Text(
                                '· $statusLabel',
                                style: _nunito(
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
                          style: _nunito(
                            size: 19,
                            weight: FontWeight.w900,
                            height: 1.25,
                            tabular: true,
                            color: totalColor,
                          ),
                        ),
                        Text(
                          elapsed,
                          style: _nunito(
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
                            style: _nunito(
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
                        style: _nunito(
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
                            style: _nunito(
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
                                style: _nunito(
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
                            style: _nunito(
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

class _PrimaryActionButton extends StatelessWidget {
  const _PrimaryActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: 52,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: _nunito(
                    size: 16,
                    weight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CenteredState extends StatelessWidget {
  const _CenteredState({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.titleColor,
    required this.message,
    required this.button,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final Color titleColor;
  final String message;
  final Widget button;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 64),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 68, color: iconColor),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: _nunito(
                size: 20,
                weight: FontWeight.w800,
                height: 1.4,
                color: titleColor,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: _nunito(
                size: 15,
                height: 1.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            button,
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onNewTable});

  final VoidCallback onNewTable;

  @override
  Widget build(BuildContext context) {
    return _CenteredState(
      icon: LucideIcons.utensilsCrossed,
      iconColor: AppColors.primary.withValues(alpha: 0.3),
      title: 'Sin mesas activas',
      titleColor: AppColors.primary,
      message: 'Abre una nueva mesa cuando lleguen clientes.',
      button: _PrimaryActionButton(
        icon: LucideIcons.plus,
        label: 'ABRIR PRIMERA MESA',
        onTap: onNewTable,
      ),
    );
  }
}

class _NoShiftState extends StatelessWidget {
  const _NoShiftState();

  @override
  Widget build(BuildContext context) {
    return _CenteredState(
      icon: LucideIcons.lock,
      iconColor: AppColors.primary.withValues(alpha: 0.5),
      title: 'Turno no iniciado',
      titleColor: AppColors.statusOrange,
      message: 'Debes iniciar el turno con tu base para operar.',
      button: _PrimaryActionButton(
        icon: LucideIcons.play,
        label: 'Iniciar Turno con Base Inicial',
        onTap: () => context.go('/'),
      ),
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'Error cargando mesas: $error',
          style: _nunito(size: 14, color: AppColors.statusRed),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

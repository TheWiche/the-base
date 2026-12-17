import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/errors/failures.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../orders/domain/entities/pending_radar_item.dart';
import '../../../orders/presentation/providers/order_providers.dart';
import '../../domain/entities/radar_bar_batch.dart';
import '../providers/radar_providers.dart';
import '../widgets/bar_mode_view.dart';
import '../widgets/chronological_radar_view.dart';
import '../widgets/grouped_table_view.dart';
import '../widgets/radar_style.dart';

/// El Radar — KDS y despacho de pedidos (`RadarScreen` de la PWA).
///
/// Tres modos:
///   1. Cronológico: por orden de llegada con tiempo individual.
///   2. Por Mesas: agrupado por mesa (comanda).
///   3. Modo Barra: consolidado por producto idéntico (preparación en masa).
///
/// Lo entregado se oculta al instante y solo reaparece si la escritura falla
/// (o si, 8 s después, la base sigue sin reflejarlo): así una fila nunca
/// parpadea de vuelta ni parece que no se entregó nada.
class RadarScreen extends ConsumerStatefulWidget {
  const RadarScreen({super.key});

  @override
  ConsumerState<RadarScreen> createState() => _RadarScreenState();
}

class _RadarScreenState extends ConsumerState<RadarScreen> {
  /// Ids entregados que la base aún no confirma (se ocultan de inmediato).
  final _hiddenIds = <int>{};
  final _safetyTimers = <Timer>[];

  @override
  void dispose() {
    for (final t in _safetyTimers) {
      t.cancel();
    }
    super.dispose();
  }

  void _hide(Iterable<int> ids) => setState(() => _hiddenIds.addAll(ids));

  void _unhide(Iterable<int> ids) {
    if (!mounted) return;
    setState(() => _hiddenIds.removeAll(ids));
  }

  /// Quita de [_hiddenIds] los que la base ya no reporta como pendientes.
  void _pruneHidden(List<PendingRadarItem> items) {
    if (_hiddenIds.isEmpty) return;
    final present = {for (final ri in items) ri.item.id};
    final stale = _hiddenIds.where((id) => !present.contains(id)).toList();
    if (stale.isNotEmpty) setState(() => _hiddenIds.removeAll(stale));
  }

  Future<void> _runDelivery(
    List<int> ids,
    Future<Failure?> Function() write,
  ) async {
    final fresh = ids.where((id) => !_hiddenIds.contains(id)).toList();
    if (fresh.isEmpty) return;
    _hide(fresh);
    final failure = await write();
    if (failure != null) {
      _unhide(fresh);
      if (mounted) AppToast.error(context, failure.message);
      return;
    }
    // Red de seguridad: si la base nunca lo refleja, deja de fingir.
    _safetyTimers.add(
      Timer(const Duration(seconds: 8), () => _unhide(fresh)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final radarAsync = ref.watch(pendingRadarItemsProvider);
    final viewMode = ref.watch(radarViewModeProvider);

    ref.listen(pendingRadarItemsProvider, (_, next) {
      next.whenData(_pruneHidden);
    });

    final deliverOne = ref.read(deliverItemProvider);
    final deliverMany = ref.read(deliverItemsBatchProvider);
    final deliverTable = ref.read(deliverTableProvider);

    final visible = radarAsync.maybeWhen(
      data: (items) =>
          items.where((ri) => !_hiddenIds.contains(ri.item.id)).toList(),
      orElse: () => const <PendingRadarItem>[],
    );

    return Scaffold(
      body: Column(
        children: [
          _RadarHeader(count: visible.length),
          _RadarViewSelector(
            currentMode: viewMode,
            onModeChanged: (mode) {
              HapticFeedback.selectionClick();
              ref.read(radarViewModeProvider.notifier).state = mode;
            },
          ),
          Expanded(
            child: radarAsync.when(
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
              error: (error, _) => _RadarErrorBody(error: error),
              data: (_) {
                if (visible.isEmpty) return const _EmptyRadarBody();
                return switch (viewMode) {
                  RadarViewMode.barra => BarModeView(
                      batches: visible.toBarBatches(),
                      onDeliverBatch: (ids) =>
                          _runDelivery(ids, () => deliverMany(ids)),
                      onDeliverSubBatch: (ids) =>
                          _runDelivery(ids, () => deliverMany(ids)),
                    ),
                  RadarViewMode.mesas => GroupedTableView(
                      groups: visible.toTableGroups(),
                      onDelivered: (id) =>
                          _runDelivery([id], () => deliverOne(id)),
                      onDeliverAll: (sessionId) => _runDelivery(
                        [
                          for (final ri in visible)
                            if (ri.tableSessionId == sessionId) ri.item.id,
                        ],
                        () => deliverTable(sessionId),
                      ),
                    ),
                  RadarViewMode.cronologico => ChronologicalRadarView(
                      items: visible,
                      onDelivered: (id) =>
                          _runDelivery([id], () => deliverOne(id)),
                    ),
                };
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ── Encabezado ────────────────────────────────────────────────────────────────

class _RadarHeader extends StatelessWidget {
  const _RadarHeader({required this.count});

  final int count;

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
          const Icon(LucideIcons.clipboardList,
              size: 26, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'El Radar',
              style: radarText(20, FontWeight.w800, scheme.onSurface),
            ),
          ),
          if (count > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.statusRed,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '$count',
                style: radarText(11, FontWeight.w900, Colors.white),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Selector de modo ──────────────────────────────────────────────────────────

class _RadarViewSelector extends StatelessWidget {
  const _RadarViewSelector({
    required this.currentMode,
    required this.onModeChanged,
  });

  final RadarViewMode currentMode;
  final ValueChanged<RadarViewMode> onModeChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outline),
        ),
        child: Row(
          children: [
            _segment(context, RadarViewMode.cronologico, 'Cronológico',
                LucideIcons.clock),
            const SizedBox(width: 4),
            _segment(context, RadarViewMode.mesas, 'Por Mesas',
                LucideIcons.receiptText),
            const SizedBox(width: 4),
            _segment(
                context, RadarViewMode.barra, 'Modo Barra', LucideIcons.wine),
          ],
        ),
      ),
    );
  }

  Widget _segment(
    BuildContext context,
    RadarViewMode mode,
    String title,
    IconData icon,
  ) {
    final active = currentMode == mode;
    final fg = active
        ? Colors.white
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onModeChanged(mode),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: BoxDecoration(
            color: active ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: radarText(12, FontWeight.w700, fg, height: 1.35),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Estados ───────────────────────────────────────────────────────────────────

class _EmptyRadarBody extends StatelessWidget {
  const _EmptyRadarBody();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.clipboardList,
              size: 72,
              color: AppColors.statusGreen.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 12),
            Text(
              'Sin pedidos pendientes',
              style: radarText(20, FontWeight.w800, AppColors.statusGreen),
            ),
            const SizedBox(height: 12),
            Text(
              'Todo entregado. Estás al día.',
              textAlign: TextAlign.center,
              style: radarText(15, FontWeight.w400,
                  Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _RadarErrorBody extends StatelessWidget {
  const _RadarErrorBody({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.circleAlert,
                color: AppColors.statusRed, size: 48),
            const SizedBox(height: 12),
            Text(
              'Error al cargar el radar',
              style: radarText(18, FontWeight.w800, AppColors.statusRed),
            ),
            const SizedBox(height: 8),
            Text(
              error.toString(),
              textAlign: TextAlign.center,
              style: radarText(12, FontWeight.w400,
                  Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

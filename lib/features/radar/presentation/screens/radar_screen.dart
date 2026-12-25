import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/errors/failures.dart';
import '../../../../core/settings/category_order_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/pwa_sheet.dart';
import '../../../bar_link/presentation/widgets/bar_link_status.dart';
import '../../../orders/domain/entities/pending_radar_item.dart';
import '../../../orders/presentation/providers/order_providers.dart';
import '../../domain/entities/radar_bar_batch.dart';
import '../../domain/radar_calc.dart';
import '../providers/radar_providers.dart';
import '../widgets/bar_batch_sheet.dart';
import '../widgets/bar_mode_view.dart';
import '../widgets/calc_bar.dart';
import '../widgets/grouped_table_view.dart';
import '../widgets/radar_style.dart';

String _batchKey(RadarBarBatch b) => '${b.productName.toLowerCase()}|${b.note ?? ''}';

/// Pedidos — KDS y despacho (`RadarScreen` de la PWA).
///
/// Dos modos:
///   1. Por Mesas (por defecto): agrupado por mesa (comanda).
///   2. Barra: tarjetas pequeñas por producto, agrupadas por categoría del menú.
///
/// El botón "Calcular" cambia el toque: en vez de entregar, cuenta lo que se va a
/// recoger y suma el valor. No guarda nada.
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

  // Calculadora: solo cuenta, nunca toca los datos.
  bool _calcOn = false;
  final RadarSelection _selection = {};

  // Hoja de un producto de la barra: se mantiene al día mientras queden unidades.
  final _openBatch = ValueNotifier<RadarBarBatch?>(null);
  String? _openKey;
  bool _sheetOpen = false;

  @override
  void dispose() {
    for (final t in _safetyTimers) {
      t.cancel();
    }
    _openBatch.dispose();
    super.dispose();
  }

  void _setUnits(int id, int units) => setState(() {
        if (units <= 0) {
          _selection.remove(id);
        } else {
          _selection[id] = units;
        }
      });

  void _toggleItem(int id, int quantity) {
    HapticFeedback.selectionClick();
    _setUnits(id, (_selection[id] ?? 0) > 0 ? 0 : quantity);
  }

  void _toggleTable(RadarTableGroup group) {
    HapticFeedback.selectionClick();
    setState(() {
      final allPicked =
          group.items.every((ri) => (_selection[ri.item.id] ?? 0) >= ri.item.quantity);
      for (final ri in group.items) {
        if (allPicked) {
          _selection.remove(ri.item.id);
        } else {
          _selection[ri.item.id] = ri.item.quantity;
        }
      }
    });
  }

  int _batchUnits(RadarBarBatch batch) =>
      batch.items.fold(0, (sum, ri) => sum + (_selection[ri.item.id] ?? 0));

  void _setBatchUnits(RadarBarBatch batch, int units) => setState(() {
        for (final ri in batch.items) {
          _selection.remove(ri.item.id);
        }
        _selection.addAll(
          distributeUnits(
              [for (final ri in batch.items) (id: ri.item.id, quantity: ri.item.quantity)], units),
        );
      });

  void _toggleBatch(RadarBarBatch batch) {
    HapticFeedback.selectionClick();
    _setBatchUnits(batch, _batchUnits(batch) > 0 ? 0 : batch.totalQuantity);
  }

  void _selectAll(List<PendingRadarItem> visible) => setState(() {
        _selection
          ..clear()
          ..addEntries([for (final ri in visible) MapEntry(ri.item.id, ri.item.quantity)]);
      });

  void _toggleCalc() {
    HapticFeedback.selectionClick();
    setState(() {
      _calcOn = !_calcOn;
      _selection.clear();
    });
  }

  void _openBatchSheet(RadarBarBatch batch) {
    HapticFeedback.selectionClick();
    _openKey = _batchKey(batch);
    _openBatch.value = batch;
    _sheetOpen = true;
    showPwaSheet<void>(
      context: context,
      builder: (ctx) => ValueListenableBuilder<RadarBarBatch?>(
        valueListenable: _openBatch,
        builder: (ctx, current, _) => current == null
            ? const SizedBox.shrink()
            : BarBatchSheet(
                batch: current,
                onDeliver: (ids) {
                  HapticFeedback.heavyImpact();
                  _runDelivery(ids, () => ref.read(deliverItemsBatchProvider)(ids));
                },
              ),
      ),
    ).whenComplete(() {
      _sheetOpen = false;
      _openKey = null;
    });
  }

  /// Keeps the open sheet in step with the live data and closes it once the product is gone.
  void _syncOpenBatch(List<RadarBarBatch> batches) {
    if (_openKey == null) return;
    final open = batches.where((b) => _batchKey(b) == _openKey).firstOrNull;
    if (open == null) {
      if (_sheetOpen) Navigator.of(context, rootNavigator: true).maybePop();
    } else {
      _openBatch.value = open;
    }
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
    final deliverTable = ref.read(deliverTableProvider);
    final categoryOrder = ref.watch(categoryOrderProvider);

    final visible = radarAsync.maybeWhen(
      data: (items) => items.where((ri) => !_hiddenIds.contains(ri.item.id)).toList(),
      orElse: () => const <PendingRadarItem>[],
    );
    final batches = visible.toBarBatches();
    if (_openKey != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncOpenBatch(batches);
      });
    }
    final summary = summarizeSelection(visible, _selection);

    return Scaffold(
      body: Column(
        children: [
          _RadarHeader(count: visible.length),
          _RadarViewSelector(
            currentMode: viewMode,
            calcOn: _calcOn,
            onToggleCalc: _toggleCalc,
            onModeChanged: (mode) {
              HapticFeedback.selectionClick();
              ref.read(radarViewModeProvider.notifier).state = mode;
            },
          ),
          const BarLinkStatus(),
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
                final bottom = _calcOn ? 24.0 : 96.0;
                return switch (viewMode) {
                  RadarViewMode.barra => BarModeView(
                      groups: groupBatchesByCategory(batches, categoryOrder),
                      onOpenBatch: _openBatchSheet,
                      calcOn: _calcOn,
                      selectedUnits: _batchUnits,
                      onToggleBatch: _toggleBatch,
                      onSetBatchUnits: _setBatchUnits,
                      bottomPadding: bottom,
                    ),
                  RadarViewMode.mesas => GroupedTableView(
                      groups: visible.toTableGroups(),
                      bottomPadding: bottom,
                      calc: _calcOn
                          ? TableCalc(
                              selection: _selection,
                              onToggleItem: _toggleItem,
                              onSetUnits: _setUnits,
                              onToggleTable: _toggleTable,
                            )
                          : null,
                      onDelivered: (id) => _runDelivery([id], () => deliverOne(id)),
                      onDeliverAll: (sessionId) => _runDelivery(
                        [
                          for (final ri in visible)
                            if (ri.tableSessionId == sessionId) ri.item.id,
                        ],
                        () => deliverTable(sessionId),
                      ),
                    ),
                };
              },
            ),
          ),
          if (_calcOn && visible.isNotEmpty)
            CalcBar(
              summary: summary,
              pendingTotal: pendingValue(visible),
              onSelectAll: () => _selectAll(visible),
              onClear: () => setState(_selection.clear),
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
          const Icon(LucideIcons.clipboardList, size: 26, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Pedidos',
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
    required this.calcOn,
    required this.onToggleCalc,
  });

  final RadarViewMode currentMode;
  final ValueChanged<RadarViewMode> onModeChanged;
  final bool calcOn;
  final VoidCallback onToggleCalc;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: scheme.outline),
                ),
                child: Row(
                  children: [
                    _segment(context, RadarViewMode.mesas, 'Por Mesas', LucideIcons.receiptText),
                    const SizedBox(width: 4),
                    _segment(context, RadarViewMode.barra, 'Barra', LucideIcons.wine),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onToggleCalc,
              child: Semantics(
                button: true,
                toggled: calcOn,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: calcOn ? AppColors.primary : scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: calcOn ? AppColors.primary : scheme.outline),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.calculator,
                        size: 16,
                        color: calcOn ? Colors.white : scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Calcular',
                        style: radarText(
                          13,
                          FontWeight.w700,
                          calcOn ? Colors.white : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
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
    final fg = active ? Colors.white : Theme.of(context).colorScheme.onSurfaceVariant;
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
              style: radarText(15, FontWeight.w400, Theme.of(context).colorScheme.onSurfaceVariant),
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
            const Icon(LucideIcons.circleAlert, color: AppColors.statusRed, size: 48),
            const SizedBox(height: 12),
            Text(
              'Error al cargar los pedidos',
              style: radarText(18, FontWeight.w800, AppColors.statusRed),
            ),
            const SizedBox(height: 8),
            Text(
              error.toString(),
              textAlign: TextAlign.center,
              style: radarText(12, FontWeight.w400, Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

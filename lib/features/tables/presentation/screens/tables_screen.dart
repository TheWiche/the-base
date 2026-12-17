import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/errors/result.dart';
import '../../../../core/services/table_counter_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/pwa_dialog.dart';
import '../../../../core/widgets/pwa_page_header.dart';
import '../../../dashboard/presentation/providers/dashboard_providers.dart';
import '../../../orders/presentation/providers/order_providers.dart';
import '../../domain/entities/table_session_entity.dart';
import '../providers/tables_view_mode_provider.dart';
import '../widgets/new_table_dialog.dart';
import '../widgets/table_style.dart';
import '../widgets/tables_buttons.dart';
import '../widgets/tables_content.dart';
import '../widgets/tables_states.dart';

/// Mesas activas. Replica la pantalla de la PWA: encabezado fijo con cambio de
/// vista / historial / menú, total en mesas, filtros y tres vistas.
class TablesScreen extends ConsumerStatefulWidget {
  const TablesScreen({super.key});

  @override
  ConsumerState<TablesScreen> createState() => _TablesScreenState();
}

class _TablesScreenState extends ConsumerState<TablesScreen> {
  Timer? _refreshTimer;
  TablesTableFilter _filter = TablesTableFilter.all;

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
      TablesTableFilter.all => sessions,
      TablesTableFilter.open => sessions.where((s) => s.status == TableStatus.open).toList(),
      TablesTableFilter.partiallyPaid =>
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
              PwaPageHeader(
                title: 'Mesas',
                actions: [
                  TablesViewModeButton(
                    mode: mode,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      ref.read(tablesViewModeProvider.notifier).cycle();
                    },
                  ),
                  PwaHeaderIconButton(
                    icon: LucideIcons.history,
                    tooltip: 'Historial de mesas',
                    size: 20,
                    color: AppColors.primary,
                    onTap: () => context.push('/tables/historial'),
                  ),
                  TablesMenuButton(onTap: () => context.push('/products')),
                ],
              ),
              Expanded(
                child: !hasShift
                    ? const TablesNoShiftState()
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
                        error: (e, _) => TablesErrorBody(error: e),
                        data: (sessions) {
                          if (sessions.isEmpty) {
                            return TablesEmptyState(
                              onNewTable: _showNewTableDialog,
                            );
                          }
                          return TablesContent(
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
              child: TablesNewTableButton(onTap: _showNewTableDialog),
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
            style: tablesNunito(size: 18, weight: FontWeight.w700, color: scheme.onSurface),
          ),
          const SizedBox(height: 16),
          Text(
            '${session.cleanApodo != null ? '"${session.cleanApodo}" — ' : ''}Mesa ${session.tableNumber}'
            '\n\nSolo se pueden eliminar mesas sin ítems activos o pagados.',
            textAlign: TextAlign.center,
            style: tablesNunito(size: 14, height: 1.5, color: scheme.onSurfaceVariant),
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
                  child: Text('Cancelar', style: tablesNunito(size: 16, weight: FontWeight.w700)),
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
                  child: Text('ELIMINAR', style: tablesNunito(size: 16, weight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final result = await ref.read(orderRepositoryProvider).deleteSession(session.id);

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

// ── Acciones del encabezado ───────────────────────────────────────────────────

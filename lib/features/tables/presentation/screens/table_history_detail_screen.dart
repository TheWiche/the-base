import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/errors/result.dart';
import '../../../../core/settings/bar_settings_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/master_ticket_view.dart';
import '../../../../core/widgets/receipt_widgets.dart';
import '../../../orders/presentation/providers/order_providers.dart';
import '../../../payments/presentation/providers/payment_providers.dart';
import '../../domain/entities/table_session_entity.dart';
import '../widgets/history_agrupado_view.dart';
import '../widgets/history_chrome.dart';
import '../widgets/history_cronologico_view.dart';

enum HistoryDetailMode {
  agrupado,
  cronologico,
}

/// Visor inmutable de SOLO LECTURA para cuentas cerradas ([TableStatus.closed]).
///
/// Dispone de:
/// 1. Interruptor toggle superior para alternar entre:
///    • Modo Agrupado: Consolidado de productos, métodos de pago y código de factura.
///    • Modo Cronológico: Línea de tiempo paso a paso con hora/minuto exacto de cada evento.
/// 2. Opción explícita en menú superior "Reabrir mesa" por si hubo un error de cobro,
///    sin estorbar la lectura ni sugerir reactivación innecesaria.
class TableHistoryDetailScreen extends ConsumerStatefulWidget {
  const TableHistoryDetailScreen({super.key, required this.sessionId});

  final int sessionId;

  @override
  ConsumerState<TableHistoryDetailScreen> createState() => _TableHistoryDetailScreenState();
}

class _TableHistoryDetailScreenState extends ConsumerState<TableHistoryDetailScreen> {
  TableSessionEntity? _session;
  HistoryDetailMode _viewMode = HistoryDetailMode.agrupado;

  @override
  Widget build(BuildContext context) {
    final sessionAsync = ref.watch(sessionByIdProvider(widget.sessionId));
    final itemsAsync = ref.watch(tableOrderProvider(widget.sessionId));
    final paymentsAsync = ref.watch(sessionPaymentsProvider(widget.sessionId));
    final barName = ref.watch(barNameProvider);

    final sessionLive = sessionAsync.valueOrNull;
    if (sessionLive != null) _session = sessionLive;
    final currentSession = _session ?? sessionLive;

    final payments = paymentsAsync.valueOrNull ?? [];

    return Scaffold(
      appBar: _buildAppBar(currentSession),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Toggle superior para alternar vista ─────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDimensions.pagePaddingH,
              AppDimensions.space8,
              AppDimensions.pagePaddingH,
              AppDimensions.space8,
            ),
            child: HistoryModeToggle(
              currentMode: _viewMode,
              onModeChanged: (mode) {
                setState(() => _viewMode = mode);
              },
            ),
          ),

          // ── Contenido del tiquete inmutable ─────────────────────────
          Expanded(
            child: itemsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Text(
                  'Error al cargar el detalle.',
                  style: AppTextStyles.bodyMedium.copyWith(color: AppColors.statusRed),
                ),
              ),
              data: (items) {
                if (items.isEmpty && currentSession == null) {
                  return const HistoryEmptyBody();
                }

                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  child: MasterTicketView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (currentSession != null)
                          HistoryReceiptHeader(
                            barName: barName,
                            session: currentSession,
                          ),
                        const DashedDivider(padding: EdgeInsets.symmetric(vertical: 10)),
                        if (_viewMode == HistoryDetailMode.agrupado)
                          HistoryAgrupadoHistoryView(
                            session: currentSession,
                            items: items,
                            payments: payments,
                          )
                        else
                          HistoryCronologicoHistoryView(
                            session: currentSession,
                            items: items,
                            payments: payments,
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  AppBar _buildAppBar(TableSessionEntity? session) {
    return AppBar(
      title: session == null
          ? Text('Historial', style: AppTextStyles.headlineSmall)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Mesa ${session.tableNumber}',
                  style: AppTextStyles.headlineSmall,
                ),
                if (session.apodo != null && session.apodo!.isNotEmpty)
                  Text(
                    '"${session.apodo}"',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.brand,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
              ],
            ),
      actions: [
        if (session != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimensions.space10,
              vertical: AppDimensions.space4,
            ),
            decoration: BoxDecoration(
              color: AppColors.statusGreen.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
              border: Border.all(
                color: AppColors.statusGreen.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.lock, size: 12, color: AppColors.statusGreen),
                const SizedBox(width: 4),
                Text(
                  'CERRADA',
                  style: AppTextStyles.statusBadge.copyWith(
                    color: AppColors.statusGreen,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(LucideIcons.ellipsisVertical),
            tooltip: 'Opciones',
            onSelected: (val) {
              if (val == 'reopen') _reopenTable(session);
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'reopen',
                child: Row(
                  children: [
                    Icon(LucideIcons.rotateCcw, color: AppColors.brand, size: 18),
                    SizedBox(width: 8),
                    Text('Reabrir mesa (error de cobro)'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _reopenTable(TableSessionEntity session) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(
          LucideIcons.rotateCcw,
          color: AppColors.brand,
          size: AppDimensions.iconXl,
        ),
        title: Text('¿Reabrir mesa ${session.tableNumber}?', style: AppTextStyles.headlineSmall),
        content: Text(
          'Use esta función solo si hubo un error en los pedidos o en el cobro. '
          'La mesa volverá a estar abierta con sus pedidos y pagos calculados.',
          style: AppTextStyles.bodyMedium,
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.spaceEvenly,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.brand,
              foregroundColor: const Color(0xFF1A0A00),
            ),
            icon: const Icon(LucideIcons.rotateCcw),
            label: const Text('REABRIR MESA'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final result = await ref.read(orderRepositoryProvider).reactivateSession(session.id);

    if (!mounted) return;

    if (result case Err(:final failure)) {
      AppToast.error(context, failure.message);
    } else {
      AppToast.success(context, 'Mesa reabierta correctamente');
      context.go('/tables');
    }
  }
}

// ── Selector toggle de modo (Agrupado vs. Cronológico) ─────────────────────────

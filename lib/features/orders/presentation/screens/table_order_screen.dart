import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import 'package:share_plus/share_plus.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/settings/bar_settings_provider.dart';
import '../../../../core/settings/category_order_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/pwa_formatters.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/pwa_dialog.dart';
import '../../../../core/widgets/pwa_page_header.dart';
import '../../../../core/widgets/pwa_sheet.dart';
import '../../../../core/widgets/receipt_widgets.dart';
import '../../../bar_link/domain/sold_out.dart';
import '../../../bar_link/presentation/providers/bar_link_provider.dart';
import '../../../payments/domain/payment_history.dart';
import '../../../payments/presentation/providers/payment_providers.dart';
import '../../../tables/domain/entities/table_session_entity.dart';
import '../../../tables/presentation/widgets/payment_history_view.dart';
import '../../domain/entities/order_item_entity.dart';
import '../providers/order_providers.dart';
import '../widgets/add_item_bottom_sheet.dart';
import '../widgets/factura_sheet.dart';
import '../widgets/table_order_sheets.dart';
import '../widgets/table_order_widgets.dart';

/// Per-table order management screen — estilo tiquete de papel.
///
/// Muestra lo que ha consumido la mesa como un tiquete (bloques por hora,
/// TOTAL/pagado/SALDO), con botonera Agregar / Cobrar / Factura / Comprobante.
/// Las acciones por ítem (cancelar/repetir) se abren por toque largo.
class TableOrderScreen extends ConsumerStatefulWidget {
  const TableOrderScreen({super.key, required this.sessionId});

  final int sessionId;

  @override
  ConsumerState<TableOrderScreen> createState() => _TableOrderScreenState();
}

class _TableOrderScreenState extends ConsumerState<TableOrderScreen> {
  // Cached so "Cargando mesa..." never flashes on navigation return.
  TableSessionEntity? _session;

  bool _closing = false;

  /// 0 = Consumo (tiquete), 1 = Pagos (historial de pagos de la mesa).
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final itemsAsync = ref.watch(tableOrderProvider(widget.sessionId));
    final payments = ref.watch(sessionPaymentsProvider(widget.sessionId)).valueOrNull ?? const [];
    final categoryOrder = ref.watch(categoryOrderProvider);
    final sessionLive = ref.watch(tableSessionByIdProvider(widget.sessionId));
    if (sessionLive != null) _session = sessionLive;
    final barName = ref.watch(barNameProvider);
    final session = _session;

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(session),
          if (session != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: PillToggle(
                options: ['Consumo', 'Pagos (${payments.length})'],
                selectedIndex: _tab,
                onChanged: (i) => setState(() => _tab = i),
              ),
            ),
          Expanded(
            child: itemsAsync.when(
              loading: () => const OrderSpinner(),
              error: (error, _) => OrderErrorBody(error: error),
              data: (items) {
                if (session == null) return const OrderSpinner();
                if (_tab == 1) {
                  final history = buildPaymentHistory(items, payments, categoryOrder);
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                    children: [
                      PaymentHistoryView(history: history),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => _sharePayments(session, history),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(44),
                          foregroundColor: Theme.of(context).colorScheme.onSurface,
                          side: BorderSide(color: Theme.of(context).colorScheme.outline),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(LucideIcons.share2, size: 16),
                        label: const Text(
                          'Compartir pagos',
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  );
                }
                return OrderReceiptBody(
                  barName: barName,
                  session: session,
                  items: items,
                  onLongPressItem: _showItemMenu,
                );
              },
            ),
          ),
          itemsAsync.maybeWhen(
            data: (items) => OrderActionBar(
              sessionId: widget.sessionId,
              items: items,
              hasSession: session != null,
              isClosed: session?.status == TableStatus.closed,
              closing: _closing,
              onAgregar: _openAddItem,
              onCerrarMesa: _closeTable,
            ),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(TableSessionEntity? session) {
    return PwaPageHeader(
      onBack: () => context.go('/tables'),
      title: session?.title ?? 'Cargando mesa...',
      subtitle: session?.subtitle,
      actions: session == null
          ? const []
          : [
              PwaHeaderIconButton(
                icon: LucideIcons.penLine,
                tooltip: 'Apodo de la mesa',
                color: AppColors.primary,
                onTap: () => _showRenameDialog(session),
              ),
              PwaHeaderIconButton(
                icon: LucideIcons.share2,
                tooltip: 'Compartir factura',
                onTap: () => FacturaSheet.show(context, widget.sessionId),
              ),
              PwaHeaderIconButton(
                icon: LucideIcons.repeat,
                tooltip: 'Repetir ronda',
                onTap: _repeatRound,
              ),
              OrderStatusPill(status: session.status),
            ],
    );
  }

  // ── Item actions ────────────────────────────────────────────────────────────

  /// Says so instead of sending the bar something it does not have.
  bool _isBlocked(OrderItemEntity item, bool? toBar) {
    if (toBar != true || !isSoldOut(item.productName, ref.read(barLinkProvider).soldOut)) {
      return false;
    }
    AppToast.error(context, 'Se acabó: ${item.productName}. No se envió a la barra.');
    return true;
  }

  void _openAddItem() {
    AddItemBottomSheet.show(
      context: context,
      tableSessionId: widget.sessionId,
      onAdd: (params) async {
        final failure =
            await ref.read(tableOrderProvider(widget.sessionId).notifier).addItem(params);
        if (failure != null && mounted) _showError(failure);
      },
    );
  }

  void _showItemMenu(OrderItemEntity item) {
    final otherTables = (ref.read(activeSessionsProvider).valueOrNull ?? const [])
        .where((s) => s.id != widget.sessionId && s.status != TableStatus.closed)
        .toList();
    showPwaSheet<void>(
      context: context,
      builder: (ctx) => OrderItemActionSheet(
        item: item,
        otherTables: otherTables,
        linkedToBar: ref.read(barLinkProvider).isLinked,
        onToBar: (toBar) {
          Navigator.of(ctx).pop();
          _setToBar(item, toBar);
        },
        onQuantity: (quantity, toBar) {
          Navigator.of(ctx).pop();
          _changeQuantity(item, quantity, toBar);
        },
        onNote: (note) {
          Navigator.of(ctx).pop();
          _updateNote(item, note);
        },
        onMove: (target) {
          Navigator.of(ctx).pop();
          _moveItem(item, target);
        },
        onRepeat: (toBar) {
          Navigator.of(ctx).pop();
          _repeatItem(item, toBar);
        },
        onCancel: () {
          Navigator.of(ctx).pop();
          _cancelItem(item);
        },
        onDelete: () {
          Navigator.of(ctx).pop();
          _deleteItem(item.id);
        },
      ),
    );
  }

  Future<void> _setToBar(OrderItemEntity item, bool toBar) async {
    if (_isBlocked(item, toBar)) return;
    final failure =
        await ref.read(tableOrderProvider(widget.sessionId).notifier).setItemToBar(item.id, toBar);
    if (!mounted) return;
    if (failure != null) {
      _showError(failure);
      return;
    }
    HapticFeedback.lightImpact();
  }

  Future<void> _changeQuantity(OrderItemEntity item, int quantity, bool? toBar) async {
    if (_isBlocked(item, toBar)) return;
    final failure = await ref
        .read(tableOrderProvider(widget.sessionId).notifier)
        .changeItemQuantity(item.id, quantity, toBar: toBar);
    if (!mounted) return;
    if (failure != null) {
      _showError(failure);
      return;
    }
    HapticFeedback.lightImpact();
  }

  Future<void> _updateNote(OrderItemEntity item, String note) async {
    final failure =
        await ref.read(tableOrderProvider(widget.sessionId).notifier).updateItemNote(item.id, note);
    if (!mounted) return;
    if (failure != null) {
      _showError(failure);
      return;
    }
    HapticFeedback.lightImpact();
  }

  Future<void> _moveItem(OrderItemEntity item, TableSessionEntity target) async {
    final notifier = ref.read(tableOrderProvider(widget.sessionId).notifier);
    final failure = await notifier.moveItem(item.id, target.id);
    if (!mounted) return;
    if (failure != null) {
      _showError(failure);
      return;
    }
    final fromSessionId = widget.sessionId;
    AppToast.success(
      context,
      'Movido a ${target.title}',
      actionLabel: 'Deshacer',
      onAction: () async {
        // The item now lives on the target table: undo from there.
        final undo =
            await ref.read(tableOrderProvider(target.id).notifier).moveItem(item.id, fromSessionId);
        if (undo != null && mounted) _showError(undo);
      },
    );
  }

  Future<void> _cancelItem(OrderItemEntity item) async {
    final failure =
        await ref.read(tableOrderProvider(widget.sessionId).notifier).cancelItem(item.id);
    if (!mounted) return;
    if (failure != null) {
      _showError(failure);
      return;
    }
    AppToast.success(
      context,
      'Cancelado: ${item.productName}',
      actionLabel: 'Deshacer',
      onAction: () async {
        final undoFailure =
            await ref.read(tableOrderProvider(widget.sessionId).notifier).uncancelItem(item.id);
        if (undoFailure != null && mounted) _showError(undoFailure);
      },
    );
  }

  Future<void> _repeatItem(OrderItemEntity item, bool? toBar) async {
    if (_isBlocked(item, toBar)) return;
    final failure = await ref
        .read(tableOrderProvider(widget.sessionId).notifier)
        .repeatItems([item.toAddItemParams(toBar: toBar)]);
    if (!mounted) return;
    if (failure != null) {
      _showError(failure);
    } else {
      _showInfo('Repetido: ${item.productName}');
    }
  }

  Future<void> _repeatRound() async {
    final items = ref.read(tableOrderProvider(widget.sessionId)).valueOrNull ?? [];
    final nonCancelled = items.where((i) => !i.isCancelled).toList();

    if (nonCancelled.isEmpty) {
      _showInfo('No hay ítems para repetir.');
      return;
    }

    // Solo la ÚLTIMA ronda: el bloque de hora (minuto) más reciente.
    String minuteKey(DateTime d) => '${d.year}-${d.month}-${d.day} ${d.hour}:${d.minute}';
    final latestOrdered =
        nonCancelled.map((i) => i.orderedAt).reduce((a, b) => a.isAfter(b) ? a : b);
    final lastKey = minuteKey(latestOrdered);
    final repeatable = nonCancelled.where((i) => minuteKey(i.orderedAt) == lastKey).toList();

    final choice = await showPwaDialog<({bool? toBar})>(
      context: context,
      builder: (ctx) => Consumer(
        builder: (_, ref, __) {
          final link = ref.watch(barLinkProvider);
          return OrderRepeatRoundContent(
            count: repeatable.length,
            linkedToBar: link.isLinked,
            soldOut: {
              for (final i in repeatable)
                if (isSoldOut(i.productName, link.soldOut)) i.productName,
            }.toList(),
            onCancel: () => Navigator.of(ctx).pop(),
            onConfirm: (toBar) => Navigator.of(ctx).pop((toBar: toBar)),
          );
        },
      ),
    );

    if (choice == null || !mounted) return;

    final failure = await ref
        .read(tableOrderProvider(widget.sessionId).notifier)
        .repeatItems(repeatable.map((i) => i.toAddItemParams(toBar: choice.toBar)).toList());
    if (!mounted) return;
    if (failure != null) {
      _showError(failure);
    } else {
      _showInfo('Ronda repetida: ${repeatable.length} ítems agregados.');
    }
  }

  Future<void> _deleteItem(int itemId) async {
    final failure =
        await ref.read(tableOrderProvider(widget.sessionId).notifier).deleteItem(itemId);
    if (failure != null && mounted) _showError(failure);
  }

  Future<void> _showRenameDialog(TableSessionEntity session) async {
    final result = await showPwaDialog<String?>(
      context: context,
      builder: (ctx) => OrderRenameApodoContent(
        initial: session.cleanApodo ?? '',
        hasApodo: session.cleanApodo != null,
      ),
    );

    if (result == null || !mounted) return;

    final failure = await ref
        .read(tableOrderProvider(widget.sessionId).notifier)
        .renameApodo(result.isEmpty ? null : result);

    if (failure != null && mounted) _showError(failure);
  }

  Future<void> _sharePayments(TableSessionEntity session, PaymentHistory history) async {
    final text = paymentHistoryText(history, money: (v) => v.toCop, time: formatTimeHHmm);
    await Share.share(
      '${session.title}\n$text',
      subject: 'Pagos Mesa ${session.tableNumber}',
    );
  }

  Future<void> _closeTable() async {
    if (_closing) return;
    // Ya liquidada (p. ej. un pago exacto la cerró): solo salir.
    if (_session?.status == TableStatus.closed) {
      context.go('/tables');
      return;
    }
    setState(() => _closing = true);
    final failure = await ref.read(tableOrderProvider(widget.sessionId).notifier).closeSession();
    if (!mounted) return;
    if (failure != null) {
      setState(() => _closing = false);
      _showError(failure);
    } else {
      AppToast.success(context, 'Mesa cerrada correctamente');
      context.go('/tables');
    }
  }

  void _showInfo(String message) => AppToast.success(context, message);

  void _showError(Failure failure) => AppToast.error(context, failure.message);
}

// ── Cuerpo del tiquete ──────────────────────────────────────────────────────────

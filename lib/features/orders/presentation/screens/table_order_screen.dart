import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/settings/bar_settings_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/master_ticket_view.dart';
import '../../../../core/widgets/pwa_dialog.dart';
import '../../../../core/widgets/pwa_page_header.dart';
import '../../../../core/widgets/pwa_sheet.dart';
import '../../../../core/widgets/receipt_widgets.dart';
import '../../../payments/presentation/providers/payment_providers.dart';
import '../../../tables/domain/entities/table_session_entity.dart';
import '../../domain/entities/order_item_entity.dart';
import '../providers/order_providers.dart';
import '../widgets/add_item_bottom_sheet.dart';
import '../widgets/factura_sheet.dart';
import '../widgets/receipt_view.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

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

  @override
  Widget build(BuildContext context) {
    final itemsAsync = ref.watch(tableOrderProvider(widget.sessionId));
    final sessionLive = ref.watch(tableSessionByIdProvider(widget.sessionId));
    if (sessionLive != null) _session = sessionLive;
    final barName = ref.watch(barNameProvider);
    final session = _session;

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(session),
          Expanded(
            child: itemsAsync.when(
              loading: () => const _Spinner(),
              error: (error, _) => _OrderErrorBody(error: error),
              data: (items) => session == null
                  ? const _Spinner()
                  : _ReceiptBody(
                      barName: barName,
                      session: session,
                      items: items,
                      onLongPressItem: _showItemMenu,
                    ),
            ),
          ),
          itemsAsync.maybeWhen(
            data: (items) => _ActionBar(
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
              _StatusPill(status: session.status),
            ],
    );
  }

  // ── Item actions ────────────────────────────────────────────────────────────

  void _openAddItem() {
    AddItemBottomSheet.show(
      context: context,
      tableSessionId: widget.sessionId,
      onAdd: (params) async {
        final failure = await ref
            .read(tableOrderProvider(widget.sessionId).notifier)
            .addItem(params);
        if (failure != null && mounted) _showError(failure);
      },
    );
  }

  void _showItemMenu(OrderItemEntity item) {
    showPwaSheet<void>(
      context: context,
      builder: (ctx) => _ItemActionSheet(
        item: item,
        onRepeat: () {
          Navigator.of(ctx).pop();
          _repeatItem(item);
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

  Future<void> _cancelItem(OrderItemEntity item) async {
    final failure = await ref
        .read(tableOrderProvider(widget.sessionId).notifier)
        .cancelItem(item.id);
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
        final undoFailure = await ref
            .read(tableOrderProvider(widget.sessionId).notifier)
            .uncancelItem(item.id);
        if (undoFailure != null && mounted) _showError(undoFailure);
      },
    );
  }

  Future<void> _repeatItem(OrderItemEntity item) async {
    final failure = await ref
        .read(tableOrderProvider(widget.sessionId).notifier)
        .repeatItems([item.toAddItemParams()]);
    if (!mounted) return;
    if (failure != null) {
      _showError(failure);
    } else {
      _showInfo('Repetido: ${item.productName}');
    }
  }

  Future<void> _repeatRound() async {
    final items =
        ref.read(tableOrderProvider(widget.sessionId)).valueOrNull ?? [];
    final nonCancelled = items.where((i) => !i.isCancelled).toList();

    if (nonCancelled.isEmpty) {
      _showInfo('No hay ítems para repetir.');
      return;
    }

    // Solo la ÚLTIMA ronda: el bloque de hora (minuto) más reciente.
    String minuteKey(DateTime d) =>
        '${d.year}-${d.month}-${d.day} ${d.hour}:${d.minute}';
    final latestOrdered = nonCancelled
        .map((i) => i.orderedAt)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    final lastKey = minuteKey(latestOrdered);
    final repeatable = nonCancelled
        .where((i) => minuteKey(i.orderedAt) == lastKey)
        .toList();

    final confirmed = await showPwaDialog<bool>(
      context: context,
      builder: (ctx) => _RepeatRoundContent(
        count: repeatable.length,
        onCancel: () => Navigator.of(ctx).pop(false),
        onConfirm: () => Navigator.of(ctx).pop(true),
      ),
    );

    if (confirmed != true || !mounted) return;

    final failure = await ref
        .read(tableOrderProvider(widget.sessionId).notifier)
        .repeatItems(repeatable.map((i) => i.toAddItemParams()).toList());
    if (!mounted) return;
    if (failure != null) {
      _showError(failure);
    } else {
      _showInfo('Ronda repetida: ${repeatable.length} ítems agregados.');
    }
  }

  Future<void> _deleteItem(int itemId) async {
    final failure = await ref
        .read(tableOrderProvider(widget.sessionId).notifier)
        .deleteItem(itemId);
    if (failure != null && mounted) _showError(failure);
  }

  Future<void> _showRenameDialog(TableSessionEntity session) async {
    final result = await showPwaDialog<String?>(
      context: context,
      builder: (ctx) => _RenameApodoContent(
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

  Future<void> _closeTable() async {
    if (_closing) return;
    // Ya liquidada (p. ej. un pago exacto la cerró): solo salir.
    if (_session?.status == TableStatus.closed) {
      context.go('/tables');
      return;
    }
    setState(() => _closing = true);
    final failure = await ref
        .read(tableOrderProvider(widget.sessionId).notifier)
        .closeSession();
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

class _ReceiptBody extends StatelessWidget {
  const _ReceiptBody({
    required this.barName,
    required this.session,
    required this.items,
    required this.onLongPressItem,
  });

  final String barName;
  final TableSessionEntity session;
  final List<OrderItemEntity> items;
  final void Function(OrderItemEntity item) onLongPressItem;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MasterTicketView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ReceiptHeader(
                  barName: barName,
                  tableNumber: session.tableNumber,
                  apodo: session.apodo,
                  openedAt: session.openedAt,
                ),
                const DashedDivider(padding: EdgeInsets.symmetric(vertical: 10)),
                ReceiptChronological(
                    items: items, onLongPressItem: onLongPressItem),
                const DashedDivider(padding: EdgeInsets.symmetric(vertical: 10)),
                ReceiptFooter(items: items),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Toca cualquier producto del tiquete para repetir o cancelar',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              height: 1.33,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Botonera inferior ────────────────────────────────────────────────────────────

class _ActionBar extends ConsumerWidget {
  const _ActionBar({
    required this.sessionId,
    required this.items,
    required this.hasSession,
    required this.isClosed,
    required this.closing,
    required this.onAgregar,
    required this.onCerrarMesa,
  });

  final int sessionId;
  final List<OrderItemEntity> items;
  final bool hasSession;
  final bool isClosed;
  final bool closing;
  final VoidCallback onAgregar;
  final VoidCallback onCerrarMesa;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;
    final finSummary = ref.watch(tableFinancialSummaryProvider(sessionId));

    final unpaidTotal = items
        .where((i) => !i.isCancelled && !i.isPaid)
        .fold(0, (s, i) => s + i.lineTotal);
    final allPaid = finSummary.isFullyPaid ||
        (items.isNotEmpty &&
            items.where((i) => !i.isCancelled).every((i) => i.isPaid));
    final hasPending = finSummary.pendingBalance > 0 || unpaidTotal > 0;

    final closeMode = isClosed || allPaid;
    final secondaryEnabled = !closing && (isClosed || allPaid || hasPending);
    final secondaryLabel = closing
        ? 'Cerrando...'
        : isClosed
            ? 'Volver a Mesas'
            : allPaid
                ? 'Cerrar Mesa'
                : 'Cobrar';

    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + bottomInset),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outline)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _BarButton(
              color: AppColors.primary,
              icon: LucideIcons.plus,
              label: 'Agregar',
              onTap: (isClosed || !hasSession) ? null : onAgregar,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _BarButton(
              color: AppColors.statusGreen,
              icon: closeMode ? LucideIcons.circleCheck : LucideIcons.receipt,
              label: secondaryLabel,
              onTap: !secondaryEnabled
                  ? null
                  : (closeMode
                      ? onCerrarMesa
                      : () => context.push('/billing/$sessionId')),
            ),
          ),
        ],
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.color,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.4 : 1,
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: 52,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 19, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: const TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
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

// ── Píldora de estado ────────────────────────────────────────────────────────────

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final TableStatus status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      TableStatus.open => const Color(0xFF10B981),
      TableStatus.partiallyPaid => const Color(0xFFD97706),
      TableStatus.closed => const Color(0xFF6B6B6D),
    };
    final label = switch (status) {
      TableStatus.open => 'ABIERTA',
      TableStatus.partiallyPaid => 'PAGO PARCIAL',
      TableStatus.closed => 'CERRADA',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.125),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Nunito',
          fontSize: 10,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.5,
          height: 1.5,
          color: color,
        ),
      ),
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: SizedBox(
        width: 32,
        height: 32,
        child: CircularProgressIndicator(
          strokeWidth: 3,
          color: AppColors.primary,
        ),
      ),
    );
  }
}

// ── Hoja de acciones del ítem ────────────────────────────────────────────────────

class _ItemActionSheet extends StatelessWidget {
  const _ItemActionSheet({
    required this.item,
    required this.onRepeat,
    required this.onCancel,
    required this.onDelete,
  });

  final OrderItemEntity item;
  final VoidCallback onRepeat;
  final VoidCallback onCancel;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget action(IconData icon, String label, Color color, VoidCallback tap) {
      return InkWell(
        onTap: tap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 12),
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: color == AppColors.primary ? scheme.onSurface : color,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${item.quantity}× ${item.productName}',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      height: 1.5,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => Navigator.of(context).pop(),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(LucideIcons.x, size: 20, color: scheme.onSurface),
                  ),
                ),
              ],
            ),
          ),
          if (!item.isCancelled)
            action(LucideIcons.repeat, 'Repetir', AppColors.primary, onRepeat),
          if (!item.isCancelled && !item.isPaid) ...[
            const SizedBox(height: 8),
            action(LucideIcons.circleX, 'Cancelar ítem', AppColors.statusRed,
                onCancel),
          ],
          if (item.isCancelled)
            action(LucideIcons.trash2, 'Eliminar', AppColors.statusRed, onDelete),
        ],
      ),
    );
  }
}

// ── Diálogos ─────────────────────────────────────────────────────────────────────

class _RepeatRoundContent extends StatelessWidget {
  const _RepeatRoundContent({
    required this.count,
    required this.onCancel,
    required this.onConfirm,
  });

  final int count;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(LucideIcons.repeat, size: 38, color: AppColors.primary),
        const SizedBox(height: 16),
        Text(
          '¿Repetir ronda?',
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Se repetirá la última ronda: $count '
          '${count == 1 ? 'ítem nuevo' : 'ítems nuevos'} (pendientes).',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 14,
            height: 1.5,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: onCancel,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  foregroundColor: scheme.onSurface,
                  side: BorderSide(color: scheme.outline),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Cancelar',
                    style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 16,
                        fontWeight: FontWeight.w700)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: onConfirm,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Repetir',
                    style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 16,
                        fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Devuelve null (cancelar), '' (quitar apodo) o el apodo nuevo.
class _RenameApodoContent extends StatefulWidget {
  const _RenameApodoContent({required this.initial, required this.hasApodo});

  final String initial;
  final bool hasApodo;

  @override
  State<_RenameApodoContent> createState() => _RenameApodoContentState();
}

class _RenameApodoContentState extends State<_RenameApodoContent> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    TextStyle style(double size, FontWeight w, Color? c) => TextStyle(
        fontFamily: 'Nunito', fontSize: size, fontWeight: w, color: c);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Apodo de la mesa',
            style: style(18, FontWeight.w700, scheme.onSurface)),
        const SizedBox(height: 16),
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outline),
          ),
          child: TextField(
            controller: _controller,
            autofocus: true,
            maxLength: 40,
            textCapitalization: TextCapitalization.sentences,
            style: style(15, FontWeight.w600, scheme.onSurface),
            cursorColor: AppColors.primary,
            decoration: InputDecoration(
              isCollapsed: true,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              counterText: '',
              hintText: 'ej. Los cumpleañeros',
              hintStyle: style(15, FontWeight.w600,
                  scheme.onSurfaceVariant.withValues(alpha: 0.6)),
            ),
            onSubmitted: (_) =>
                Navigator.of(context).pop(_controller.text.trim()),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              style: TextButton.styleFrom(
                foregroundColor: scheme.onSurfaceVariant,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              child: Text('Cancelar', style: style(14, FontWeight.w700, null)),
            ),
            if (widget.hasApodo) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => Navigator.of(context).pop(''),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.statusRed,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                child: Text('Quitar', style: style(14, FontWeight.w700, null)),
              ),
            ],
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop(_controller.text.trim()),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child:
                  Text('Guardar', style: style(14, FontWeight.w800, Colors.white)),
            ),
          ],
        ),
      ],
    );
  }
}

// ── Error state ──────────────────────────────────────────────────────────────────

class _OrderErrorBody extends StatelessWidget {
  const _OrderErrorBody({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.pagePaddingH),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.circleAlert,
                color: AppColors.statusRed, size: 48),
            const SizedBox(height: AppDimensions.space12),
            Text('Error al cargar el pedido',
                style: AppTextStyles.headlineSmall
                    .copyWith(color: AppColors.statusRed)),
            const SizedBox(height: AppDimensions.space8),
            Text(error.toString(),
                style: AppTextStyles.bodySmall, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/master_ticket_view.dart';
import '../../../../core/widgets/receipt_widgets.dart';
import '../../../payments/presentation/providers/payment_providers.dart';
import '../../../tables/domain/entities/table_session_entity.dart';
import '../../domain/entities/order_item_entity.dart';
import 'receipt_view.dart';

class OrderReceiptBody extends StatelessWidget {
  const OrderReceiptBody({
    super.key,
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
                ReceiptChronological(items: items, onLongPressItem: onLongPressItem),
                const DashedDivider(padding: EdgeInsets.symmetric(vertical: 10)),
                ReceiptFooter(items: items),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Toca un producto del tiquete para editarlo, moverlo o cancelarlo',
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

class OrderActionBar extends ConsumerWidget {
  const OrderActionBar({
    super.key,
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

    final unpaidTotal =
        items.where((i) => !i.isCancelled && !i.isPaid).fold(0, (s, i) => s + i.lineTotal);
    final allPaid = finSummary.isFullyPaid ||
        (items.isNotEmpty && items.where((i) => !i.isCancelled).every((i) => i.isPaid));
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
            child: OrderBarButton(
              color: AppColors.primary,
              icon: LucideIcons.plus,
              label: 'Agregar',
              onTap: (isClosed || !hasSession) ? null : onAgregar,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OrderBarButton(
              color: AppColors.statusGreen,
              icon: closeMode ? LucideIcons.circleCheck : LucideIcons.receipt,
              label: secondaryLabel,
              onTap: !secondaryEnabled
                  ? null
                  : (closeMode ? onCerrarMesa : () => context.push('/billing/$sessionId')),
            ),
          ),
        ],
      ),
    );
  }
}

class OrderBarButton extends StatelessWidget {
  const OrderBarButton({
    super.key,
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

class OrderStatusPill extends StatelessWidget {
  const OrderStatusPill({super.key, required this.status});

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

class OrderSpinner extends StatelessWidget {
  const OrderSpinner({super.key});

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

class OrderErrorBody extends StatelessWidget {
  const OrderErrorBody({super.key, required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.pagePaddingH),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.circleAlert, color: AppColors.statusRed, size: 48),
            const SizedBox(height: AppDimensions.space12),
            Text('Error al cargar el pedido',
                style: AppTextStyles.headlineSmall.copyWith(color: AppColors.statusRed)),
            const SizedBox(height: AppDimensions.space8),
            Text(error.toString(), style: AppTextStyles.bodySmall, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/settings/category_order_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/master_ticket_view.dart';
import '../../../../core/widgets/receipt_widgets.dart';
import '../../../orders/domain/entities/order_item_entity.dart';
import '../../../orders/presentation/widgets/receipt_view.dart';
import '../../../tables/domain/entities/table_session_entity.dart';
import '../../domain/entities/billing_selection.dart';
import '../providers/payment_providers.dart';
import 'billing_bottom_bar.dart';
import 'billing_style.dart';

class BillingReceipt extends StatelessWidget {
  const BillingReceipt({
    super.key,
    required this.barName,
    required this.session,
    required this.grouped,
    required this.categoryOrder,
    required this.selectableItems,
    required this.selection,
    required this.finSummary,
    required this.collapsedCats,
    required this.onToggleCat,
    required this.onToggle,
    required this.onOpenStepper,
  });

  final String barName;
  final TableSessionEntity? session;
  final bool grouped;
  final CategoryOrderNotifier categoryOrder;
  final List<OrderItemEntity> selectableItems;
  final BillingSelection selection;
  final TableFinancialSummary finSummary;
  final Set<String> collapsedCats;
  final void Function(String) onToggleCat;
  final void Function(OrderItemEntity) onToggle;

  /// Abre el selector de unidades de una línea con varias unidades.
  final void Function(OrderItemEntity) onOpenStepper;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: MasterTicketView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (session != null)
              ReceiptHeader(
                barName: barName,
                tableNumber: session!.tableNumber,
                apodo: null,
                openedAt: session!.openedAt,
              )
            else
              Text(
                barName.toUpperCase(),
                style: AppTextStyles.receiptTitle.copyWith(color: scheme.onSurface),
                textAlign: TextAlign.center,
              ),

            // Resumen de abonos si ya hay pagos previos
            if (finSummary.totalPaid > 0) ...[
              const DashedDivider(padding: EdgeInsets.symmetric(vertical: 8)),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.statusGreen.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Total Consumos',
                            style: AppTextStyles.receiptSmall.copyWith(color: scheme.onSurface)),
                        Text(finSummary.totalAccount.toCop,
                            style:
                                AppTextStyles.receiptSmallBold.copyWith(color: scheme.onSurface)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Abonos Recibidos',
                            style: AppTextStyles.receiptSmall
                                .copyWith(color: AppColors.secondaryDark)),
                        Text('− ${finSummary.totalPaid.toCop}',
                            style: AppTextStyles.receiptSmallBold
                                .copyWith(color: AppColors.secondaryDark)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Saldo Pendiente',
                              style:
                                  AppTextStyles.receiptBodyBold.copyWith(color: scheme.onSurface)),
                          Text(finSummary.pendingBalance.toCop,
                              style: AppTextStyles.receiptBodyBold
                                  .copyWith(color: AppColors.statusOrange)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const DashedDivider(padding: EdgeInsets.symmetric(vertical: 8)),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'TOCA PARA SELECCIONAR ÍTEMS',
                style: AppTextStyles.receiptSmall.copyWith(color: scheme.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
            ),
            if (selectableItems.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  finSummary.pendingBalance == 0
                      ? 'Cuenta saldada en su totalidad.'
                      : 'Todos los ítems están saldados.',
                  style: AppTextStyles.receiptBody.copyWith(color: scheme.onSurfaceVariant),
                  textAlign: TextAlign.center,
                ),
              )
            else if (grouped)
              ..._buildGrouped(context)
            else
              ..._buildChronological(context),
            const DashedDivider(padding: EdgeInsets.symmetric(vertical: 8)),
            BillingSelectedTotalRow(items: selectableItems, selection: selection),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildChronological(BuildContext context) {
    final blocks = <String, List<OrderItemEntity>>{};
    for (final it in selectableItems) {
      final key = DateFormat('HH:mm', 'es_CO').format(it.orderedAt);
      blocks.putIfAbsent(key, () => []).add(it);
    }
    return [
      for (final entry in blocks.entries) ...[
        ReceiptTimeHeader(label: entry.key, top: 8),
        for (final it in entry.value) _line(it),
      ],
    ];
  }

  List<Widget> _buildGrouped(BuildContext context) {
    final byCat = <String, List<OrderItemEntity>>{};
    for (final it in selectableItems) {
      byCat.putIfAbsent(it.menuCategoryOrOther, () => []).add(it);
    }
    final cats = byCat.keys.toList()
      ..sort((a, b) => categoryOrder.indexOf(a).compareTo(categoryOrder.indexOf(b)));
    return [
      for (final cat in cats) ...[
        ReceiptCategoryHeader(
          label: cat,
          top: 10,
          fontSize: 13,
          count: byCat[cat]!.fold(0, (s, i) => s + i.quantity),
          subtotal: byCat[cat]!.fold(0, (s, i) => s + i.lineTotal),
          collapsed: collapsedCats.contains(cat),
          onToggle: () => onToggleCat(cat),
        ),
        if (!collapsedCats.contains(cat))
          for (final it in byCat[cat]!) _line(it),
      ],
    ];
  }

  Widget _line(OrderItemEntity item) => BillingSelectableLine(
        key: ValueKey(item.id),
        item: item,
        selectedQty: selection.quantityOf(item.id),
        onTap: () => onToggle(item),
        onOpenStepper: item.quantity > 1 ? () => onOpenStepper(item) : null,
      );
}

/// Línea seleccionable del cobro (`BillingLine` de la PWA).
class BillingSelectableLine extends StatelessWidget {
  const BillingSelectableLine({
    super.key,
    required this.item,
    required this.selectedQty,
    required this.onTap,
    this.onOpenStepper,
  });

  final OrderItemEntity item;

  /// Unidades seleccionadas (0 = sin seleccionar, 1..item.quantity).
  final int selectedQty;
  final VoidCallback onTap;

  /// Solo no nulo cuando item.quantity > 1: abre el selector de unidades.
  final VoidCallback? onOpenStepper;

  bool get _selected => selectedQty > 0;
  bool get _isPartial => _selected && selectedQty < item.quantity;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const partialColor = AppColors.primary;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: _isPartial
            ? partialColor.withValues(alpha: 0.15)
            : _selected
                ? AppColors.statusGreen.withValues(alpha: 0.18)
                : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: _isPartial ? partialColor.withValues(alpha: 0.5) : Colors.transparent,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      _selected ? LucideIcons.squareCheck : LucideIcons.square,
                      size: 18,
                      color: _isPartial
                          ? partialColor
                          : _selected
                              ? AppColors.secondaryDark
                              : scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isPartial
                              ? '$selectedQty/${item.quantity}× ${item.productName}'
                              : '${item.quantity}× ${item.productName}',
                          style: AppTextStyles.receiptBody.copyWith(color: scheme.onSurface),
                        ),
                        if (item.note != null && item.note!.trim().isNotEmpty)
                          Text(
                            '↳ ${item.note!.trim()}',
                            style: AppTextStyles.receiptSmall.copyWith(
                              color: AppColors.statusOrange,
                              fontWeight: FontWeight.w600,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    (_isPartial ? item.price * selectedQty : item.lineTotal).toCop,
                    style: AppTextStyles.receiptBodyBold.copyWith(
                      color: scheme.onSurface,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (onOpenStepper != null) ...[
            const SizedBox(width: 8),
            Tooltip(
              message: 'Cobrar unidades parciales',
              child: InkWell(
                onTap: onOpenStepper,
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: scheme.outline),
                  ),
                  child: const Icon(LucideIcons.pointer, size: 14, color: AppColors.primary),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class BillingSelectedTotalRow extends StatelessWidget {
  const BillingSelectedTotalRow({super.key, required this.items, required this.selection});

  final List<OrderItemEntity> items;
  final BillingSelection selection;

  @override
  Widget build(BuildContext context) {
    final total = selection.subtotalOf(items);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text('SELECCIONADO',
            style: AppTextStyles.receiptTotal
                .copyWith(color: Theme.of(context).colorScheme.onSurface)),
        Text(total.toCop,
            style: AppTextStyles.receiptTotal.copyWith(color: AppColors.secondaryDark)),
      ],
    );
  }
}

// ── Stepper fraccionado de unidades ──────────────────────────────────────────

/// Contenido del sheet "¿Cuántas unidades cobrar?" (`UnitStepperSheet`).
///
/// Ejemplo: "3 Coronitas" → stepper de 1..3. Si el mesero elige 1, se registra
/// 1 unidad como pagada y quedan 2 pendientes en la mesa.
class BillingUnitStepperContent extends StatefulWidget {
  const BillingUnitStepperContent({
    super.key,
    required this.item,
    required this.initialQty,
    required this.onConfirm,
  });

  final OrderItemEntity item;
  final int initialQty;
  final void Function(int qty) onConfirm;

  @override
  State<BillingUnitStepperContent> createState() => BillingUnitStepperContentState();
}

class BillingUnitStepperContentState extends State<BillingUnitStepperContent> {
  late int _qty = widget.initialQty.clamp(1, widget.item.quantity);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final item = widget.item;
    final subtotal = item.price * _qty;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('¿Cuántas unidades cobrar?',
              style: billingSheetStyle(18, FontWeight.w700, scheme.onSurface)),
          Text('${item.productName} · ${item.quantity} uds. disponibles',
              style: billingSheetStyle(13, FontWeight.w400, scheme.onSurfaceVariant)),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              BillingStepButton(
                icon: LucideIcons.minus,
                onTap: _qty > 1 ? () => setState(() => _qty--) : null,
              ),
              const SizedBox(width: 24),
              Column(
                children: [
                  Text('$_qty',
                      style: billingSheetStyle(32, FontWeight.w900, AppColors.primary, height: 1)),
                  const SizedBox(height: 4),
                  Text('de ${item.quantity}',
                      style: billingSheetStyle(12, FontWeight.w400, scheme.onSurfaceVariant)),
                ],
              ),
              const SizedBox(width: 24),
              BillingStepButton(
                icon: LucideIcons.plus,
                onTap: _qty < item.quantity ? () => setState(() => _qty++) : null,
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Subtotal seleccionado',
                    style: billingSheetStyle(14, FontWeight.w700, scheme.onSurface)),
                Text(subtotal.toCop,
                    style: billingSheetStyle(18, FontWeight.w800, AppColors.primary)),
              ],
            ),
          ),
          const SizedBox(height: 20),
          BillingGreenButton(
            icon: LucideIcons.check,
            label: 'Cobrar $_qty ${_qty == 1 ? 'unidad' : 'unidades'} · ${subtotal.toCop}',
            onTap: () => widget.onConfirm(_qty),
          ),
        ],
      ),
    );
  }
}

class BillingStepButton extends StatelessWidget {
  const BillingStepButton({super.key, required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.35 : 1,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.primary.withValues(alpha: 0.12),
          ),
          child: Icon(icon, size: 22, color: AppColors.primary),
        ),
      ),
    );
  }
}

// ── Barra inferior ───────────────────────────────────────────────────────────

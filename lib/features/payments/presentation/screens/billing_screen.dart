import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/settings/bar_settings_provider.dart';
import '../../../../core/settings/category_order_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/master_ticket_view.dart';
import '../../../../core/widgets/pwa_page_header.dart';
import '../../../../core/widgets/pwa_sheet.dart';
import '../../../../core/widgets/receipt_widgets.dart';
import '../../../orders/domain/entities/order_item_entity.dart';
import '../../../orders/presentation/providers/order_providers.dart';
import '../../../orders/presentation/widgets/factura_sheet.dart';
import '../../../orders/presentation/widgets/receipt_view.dart';
import '../../../tables/domain/entities/table_session_entity.dart';
import '../../domain/entities/billing_selection.dart';
import '../../domain/entities/payment_receipt_entity.dart';
import '../providers/payment_providers.dart';

/// Pantalla de Cobro — estilo tiquete, igual a `BillingScreen` de la PWA.
///
/// Soporta:
/// 1. Cobro selectivo de ítems específicos con selección fraccionada de unidades.
/// 2. Cobro del saldo pendiente sin marcar ítem por ítem.
/// 3. Abonos generales cuando ya hay pagos que no corresponden a ítems.
///
/// Pagos disponibles: Efectivo, Transferencia y Pago exacto (efectivo).
class BillingScreen extends ConsumerStatefulWidget {
  const BillingScreen({super.key, required this.sessionId});

  final int sessionId;

  @override
  ConsumerState<BillingScreen> createState() => _BillingScreenState();
}

/// Qué se va a cobrar: ítems elegidos, el saldo completo o un abono general.
class _PaymentTarget {
  const _PaymentTarget({
    required this.quantities,
    required this.amount,
    required this.isGeneralAdvance,
  });

  /// itemId → unidades a pagar (vacío en un abono general).
  final Map<int, int> quantities;
  final int amount;
  final bool isGeneralAdvance;

  List<int> get itemIds => quantities.keys.toList();
}

class _BillingScreenState extends ConsumerState<BillingScreen> {
  TableSessionEntity? _session;

  /// 0 = cronológica (bloques por hora) · 1 = agrupada (por categoría).
  int _mode = 0;

  /// Categorías plegadas en la vista agrupada.
  final _collapsedCats = <String>{};

  /// Evita doble toque mientras se registra el pago exacto.
  bool _recordingExact = false;

  int get sessionId => widget.sessionId;

  void _maybeAutoPop(List<OrderItemEntity> items) {
    final billable = items.where((i) => !i.isCancelled).toList();
    final unpaid = billable.where((i) => !i.isPaid).toList();
    if (billable.isEmpty || unpaid.isNotEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route != null && !route.isCurrent) return;
      if (context.canPop()) context.pop();
    });
  }

  /// Selección válida (sin ítems ya pagados/cancelados y con unidades topadas).
  Map<int, int> _validSelection(
    List<OrderItemEntity> unpaid,
    BillingSelection selection,
  ) {
    final valid = <int, int>{};
    for (final item in unpaid) {
      final q = selection.quantityOf(item.id);
      if (q > 0) valid[item.id] = q > item.quantity ? item.quantity : q;
    }
    return valid;
  }

  _PaymentTarget _targetFor(
    List<OrderItemEntity> unpaid,
    BillingSelection selection,
    int pending,
  ) {
    final valid = _validSelection(unpaid, selection);
    final selectedSubtotal = unpaid.fold<int>(
        0, (s, i) => s + i.price * (valid[i.id] ?? 0));
    if (selectedSubtotal > 0) {
      return _PaymentTarget(
        quantities: valid,
        amount: selectedSubtotal,
        isGeneralAdvance: false,
      );
    }
    final unpaidTotal = unpaid.fold<int>(0, (s, i) => s + i.lineTotal);
    if (unpaid.isNotEmpty && pending >= unpaidTotal) {
      return _PaymentTarget(
        quantities: {for (final i in unpaid) i.id: i.quantity},
        amount: pending,
        isGeneralAdvance: false,
      );
    }
    return _PaymentTarget(
      quantities: const {},
      amount: pending,
      isGeneralAdvance: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final itemsAsync = ref.watch(tableOrderProvider(sessionId));
    final sessionLive = ref.watch(tableSessionByIdProvider(sessionId));
    if (sessionLive != null) _session = sessionLive;
    final barName = ref.watch(barNameProvider);
    final selection = ref.watch(billingSelectionProvider(sessionId));
    final finSummary = ref.watch(tableFinancialSummaryProvider(sessionId));
    final isDark = Theme.of(context).brightness == Brightness.dark;

    ref.listen(tableOrderProvider(sessionId), (_, next) {
      next.whenData(_maybeAutoPop);
    });
    itemsAsync.whenData(_maybeAutoPop);

    final session = _session;

    return Scaffold(
      body: Column(
        children: [
          PwaPageHeader(
            onBack: () => context.canPop()
                ? context.pop()
                : context.go('/tables/$sessionId/orders'),
            title: session == null ? 'Cobrar' : 'Cobrar — ${session.title}',
            subtitle: session?.subtitle,
            actions: [
              PwaHeaderIconButton(
                icon: LucideIcons.share2,
                tooltip: 'Compartir factura',
                onTap: () => FacturaSheet.show(context, sessionId),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: PillToggle(
              options: const ['Cronológica', 'Agrupada'],
              selectedIndex: _mode,
              onChanged: (i) => setState(() => _mode = i),
              isDark: isDark,
            ),
          ),
          Expanded(
            child: itemsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => _ErrorBody(error: e),
              data: (items) {
                final unpaid = items
                    .where((i) => !i.isCancelled && !i.isPaid)
                    .toList()
                  ..sort((a, b) => a.orderedAt.compareTo(b.orderedAt));

                return _BillingReceipt(
                  barName: barName,
                  session: session,
                  grouped: _mode == 1,
                  categoryOrder: ref.watch(categoryOrderProvider.notifier),
                  selectableItems: unpaid,
                  selection: selection,
                  finSummary: finSummary,
                  collapsedCats: _collapsedCats,
                  onToggleCat: (cat) => setState(() {
                    _collapsedCats.contains(cat)
                        ? _collapsedCats.remove(cat)
                        : _collapsedCats.add(cat);
                  }),
                  onToggle: (item) => ref
                      .read(billingSelectionProvider(sessionId).notifier)
                      .toggle(item.id, item.quantity),
                  onOpenStepper: (item) => _showUnitStepper(item, selection),
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: itemsAsync.maybeWhen(
        data: (items) {
          final unpaid =
              items.where((i) => !i.isCancelled && !i.isPaid).toList();
          final target =
              _targetFor(unpaid, selection, finSummary.pendingBalance);
          final selectedCount = _validSelection(unpaid, selection).length;
          final targetAmount =
              selectedCount > 0 ? target.amount : finSummary.pendingBalance;

          return _BottomBar(
            selectedCount: selectedCount,
            targetAmount: targetAmount,
            pendingBalance: finSummary.pendingBalance,
            recordingExact: _recordingExact,
            onSelectAll: () => ref
                .read(billingSelectionProvider(sessionId).notifier)
                .selectAll({for (final i in unpaid) i.id: i.quantity}),
            onClearAll: () => ref
                .read(billingSelectionProvider(sessionId).notifier)
                .clearAll(),
            onCharge: () => _showPaymentMethodSheet(
              target: target,
              selectedCount: selectedCount,
              hasUnpaid: unpaid.isNotEmpty,
            ),
          );
        },
        orElse: () => const SizedBox.shrink(),
      ),
    );
  }

  // ── Selector de método de pago ─────────────────────────────────────────────

  void _showPaymentMethodSheet({
    required _PaymentTarget target,
    required int selectedCount,
    required bool hasUnpaid,
  }) {
    if (_recordingExact || target.amount <= 0) return;
    showPwaSheet<void>(
      context: context,
      builder: (ctx) => _PaymentMethodContent(
        amount: target.amount,
        selectedCount: selectedCount,
        hasUnpaid: hasUnpaid,
        onPickMethod: (method) {
          Navigator.of(ctx).pop();
          _navigateToPayment(method: method, target: target);
        },
        onExactCash: () {
          Navigator.of(ctx).pop();
          _recordExactCash(target);
        },
      ),
    );
  }

  void _navigateToPayment({
    required PaymentMethod method,
    required _PaymentTarget target,
  }) {
    if (_recordingExact || target.amount <= 0) return;
    final args = PaymentNavigationArgs(
      sessionId: sessionId,
      selectedItemIds: target.itemIds,
      selectedQuantities: target.quantities,
      billSubtotal: target.amount,
      isGeneralAdvance: target.isGeneralAdvance,
    );
    final path = method == PaymentMethod.cash
        ? '/billing/$sessionId/cash'
        : '/billing/$sessionId/transfer';
    context.push(path, extra: args);
  }

  /// Pago exacto: efectivo por el total sin escribir monto.
  Future<void> _recordExactCash(_PaymentTarget target) async {
    if (_recordingExact || target.amount <= 0) return;
    setState(() => _recordingExact = true);
    // El toast debe salir aunque esta pantalla se cierre al saldar la cuenta.
    final toastContext = Navigator.of(context, rootNavigator: true).context;
    final amount = target.amount;
    try {
      final failure =
          await ref.read(paymentNotifierProvider.notifier).recordPayment(
                RecordPaymentParams(
                  tableSessionId: sessionId,
                  selectedItemIds: target.itemIds,
                  selectedQuantities: target.quantities,
                  amountPaid: amount,
                  billSubtotal: amount,
                  paymentMethod: PaymentMethod.cash,
                  isGeneralAdvance: target.isGeneralAdvance,
                ),
              );
      if (failure != null) {
        if (toastContext.mounted) AppToast.error(toastContext, failure.message);
        return;
      }
      if (mounted) {
        ref.read(billingSelectionProvider(sessionId).notifier).clearAll();
      }
      if (toastContext.mounted) {
        AppToast.success(toastContext, 'Pago exacto registrado: ${amount.toCop}');
      }
    } finally {
      if (mounted) setState(() => _recordingExact = false);
    }
  }

  // ── Stepper fraccionado de unidades ────────────────────────────────────────

  /// Sheet con un stepper para elegir cuántas unidades de [item] cobrar
  /// (1 … item.quantity). Solo para ítems con cantidad > 1.
  void _showUnitStepper(OrderItemEntity item, BillingSelection selection) {
    showPwaSheet<void>(
      context: context,
      builder: (ctx) => _UnitStepperContent(
        item: item,
        initialQty: selection.quantityOf(item.id).clamp(1, item.quantity),
        onConfirm: (qty) {
          HapticFeedback.mediumImpact();
          Navigator.of(ctx).pop();
          ref
              .read(billingSelectionProvider(sessionId).notifier)
              .setQuantity(item.id, qty);
        },
      ),
    );
  }
}

// ── Recibo de cobro ──────────────────────────────────────────────────────────

class _BillingReceipt extends StatelessWidget {
  const _BillingReceipt({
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
                            style: AppTextStyles.receiptSmall
                                .copyWith(color: scheme.onSurface)),
                        Text(finSummary.totalAccount.toCop,
                            style: AppTextStyles.receiptSmallBold
                                .copyWith(color: scheme.onSurface)),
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
                              style: AppTextStyles.receiptBodyBold
                                  .copyWith(color: scheme.onSurface)),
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
                style: AppTextStyles.receiptSmall
                    .copyWith(color: scheme.onSurfaceVariant),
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
                  style: AppTextStyles.receiptBody
                      .copyWith(color: scheme.onSurfaceVariant),
                  textAlign: TextAlign.center,
                ),
              )
            else if (grouped)
              ..._buildGrouped(context)
            else
              ..._buildChronological(context),
            const DashedDivider(padding: EdgeInsets.symmetric(vertical: 8)),
            _SelectedTotalRow(items: selectableItems, selection: selection),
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
        ReceiptTimeHeader(label: entry.key),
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
      ..sort((a, b) =>
          categoryOrder.indexOf(a).compareTo(categoryOrder.indexOf(b)));
    return [
      for (final cat in cats) ...[
        ReceiptCategoryHeader(
          label: cat,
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

  Widget _line(OrderItemEntity item) => _SelectableLine(
        key: ValueKey(item.id),
        item: item,
        selectedQty: selection.quantityOf(item.id),
        onTap: () => onToggle(item),
        onOpenStepper: item.quantity > 1 ? () => onOpenStepper(item) : null,
      );
}

/// Línea seleccionable del cobro (`BillingLine` de la PWA).
class _SelectableLine extends StatelessWidget {
  const _SelectableLine({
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
          color: _isPartial
              ? partialColor.withValues(alpha: 0.5)
              : Colors.transparent,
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
                          style: AppTextStyles.receiptBody
                              .copyWith(color: scheme.onSurface),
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
                    (_isPartial ? item.price * selectedQty : item.lineTotal)
                        .toCop,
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
                  child: const Icon(LucideIcons.pointer,
                      size: 14, color: AppColors.primary),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SelectedTotalRow extends StatelessWidget {
  const _SelectedTotalRow({required this.items, required this.selection});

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
            style: AppTextStyles.receiptTotal
                .copyWith(color: AppColors.secondaryDark)),
      ],
    );
  }
}

// ── Stepper fraccionado de unidades ──────────────────────────────────────────

/// Contenido del sheet "¿Cuántas unidades cobrar?" (`UnitStepperSheet`).
///
/// Ejemplo: "3 Coronitas" → stepper de 1..3. Si el mesero elige 1, se registra
/// 1 unidad como pagada y quedan 2 pendientes en la mesa.
class _UnitStepperContent extends StatefulWidget {
  const _UnitStepperContent({
    required this.item,
    required this.initialQty,
    required this.onConfirm,
  });

  final OrderItemEntity item;
  final int initialQty;
  final void Function(int qty) onConfirm;

  @override
  State<_UnitStepperContent> createState() => _UnitStepperContentState();
}

class _UnitStepperContentState extends State<_UnitStepperContent> {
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
              style: _sheetStyle(18, FontWeight.w700, scheme.onSurface)),
          Text('${item.productName} · ${item.quantity} uds. disponibles',
              style: _sheetStyle(13, FontWeight.w400, scheme.onSurfaceVariant)),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _StepButton(
                icon: LucideIcons.minus,
                onTap: _qty > 1 ? () => setState(() => _qty--) : null,
              ),
              const SizedBox(width: 24),
              Column(
                children: [
                  Text('$_qty',
                      style: _sheetStyle(32, FontWeight.w900, AppColors.primary,
                          height: 1)),
                  const SizedBox(height: 4),
                  Text('de ${item.quantity}',
                      style: _sheetStyle(
                          12, FontWeight.w400, scheme.onSurfaceVariant)),
                ],
              ),
              const SizedBox(width: 24),
              _StepButton(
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
                    style: _sheetStyle(14, FontWeight.w700, scheme.onSurface)),
                Text(subtotal.toCop,
                    style: _sheetStyle(18, FontWeight.w800, AppColors.primary)),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _GreenButton(
            icon: LucideIcons.check,
            label:
                'Cobrar $_qty ${_qty == 1 ? 'unidad' : 'unidades'} · ${subtotal.toCop}',
            onTap: () => widget.onConfirm(_qty),
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.onTap});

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

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.selectedCount,
    required this.targetAmount,
    required this.pendingBalance,
    required this.recordingExact,
    required this.onSelectAll,
    required this.onClearAll,
    required this.onCharge,
  });

  final int selectedCount;
  final int targetAmount;
  final int pendingBalance;
  final bool recordingExact;
  final VoidCallback onSelectAll;
  final VoidCallback onClearAll;
  final VoidCallback onCharge;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;

    Widget textButton(String label, VoidCallback tap) => InkWell(
          onTap: tap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Text(label,
                style: _sheetStyle(13, FontWeight.w700, scheme.onSurfaceVariant,
                    height: 1.5)),
          ),
        );

    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + bottomInset),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outline)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              textButton('Todos', onSelectAll),
              const SizedBox(width: 8),
              textButton('Ninguno', onClearAll),
              const Spacer(),
              Text(
                selectedCount > 0 ? 'Selección:' : 'Saldo pendiente:',
                style: _sheetStyle(12, FontWeight.w700, scheme.onSurfaceVariant),
              ),
              const SizedBox(width: 8),
              Text(
                targetAmount.toCop,
                style: AppTextStyles.receiptBodyBold.copyWith(
                  color: AppColors.statusGreen,
                  fontSize: 15,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _GreenButton(
            icon: LucideIcons.receipt,
            iconSize: 19,
            label: recordingExact
                ? 'Registrando pago...'
                : selectedCount > 0
                    ? 'Cobrar seleccionados ($selectedCount)'
                    : pendingBalance > 0
                        ? 'Cobrar saldo pendiente (${pendingBalance.toCop})'
                        : 'Cuenta saldada',
            onTap: (targetAmount <= 0 || recordingExact) ? null : onCharge,
            disabledOpacity: 0.4,
          ),
        ],
      ),
    );
  }
}

class _GreenButton extends StatelessWidget {
  const _GreenButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconSize = 18,
    this.disabledOpacity = 0.5,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double iconSize;
  final double disabledOpacity;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? disabledOpacity : 1,
      child: Material(
        color: AppColors.statusGreen,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: 52,
            width: double.infinity,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: iconSize, color: Colors.white),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _sheetStyle(15, FontWeight.w800, Colors.white),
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

// ── Selector de método de pago ───────────────────────────────────────────────

/// Contenido del sheet "¿Cómo paga …?" (`PaymentMethodSheet` de la PWA).
class _PaymentMethodContent extends StatelessWidget {
  const _PaymentMethodContent({
    required this.amount,
    required this.selectedCount,
    required this.hasUnpaid,
    required this.onPickMethod,
    required this.onExactCash,
  });

  final int amount;
  final int selectedCount;
  final bool hasUnpaid;
  final void Function(PaymentMethod) onPickMethod;
  final VoidCallback onExactCash;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            selectedCount > 0
                ? '¿Cómo paga ${amount.toCop}?'
                : '¿Cómo paga el saldo (${amount.toCop})?',
            style: _sheetStyle(18, FontWeight.w700, scheme.onSurface),
          ),
          if (selectedCount == 0 && hasUnpaid)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Se cobrará el saldo pendiente de la mesa sin necesidad de marcar ítem por ítem.',
                style: _sheetStyle(12.5, FontWeight.w400, scheme.onSurfaceVariant),
              ),
            ),
          const SizedBox(height: 12),
          _MethodTile(
            icon: LucideIcons.banknote,
            label: 'EFECTIVO',
            description: 'Calcula el vuelto automáticamente.',
            color: AppColors.statusGreen,
            onTap: () => onPickMethod(PaymentMethod.cash),
          ),
          const SizedBox(height: 12),
          _MethodTile(
            icon: LucideIcons.smartphone,
            label: 'TRANSFERENCIA',
            description: 'Foto del comprobante y listo.',
            color: AppColors.statusBlue,
            onTap: () => onPickMethod(PaymentMethod.transfer),
          ),
          const SizedBox(height: 12),
          _MethodTile(
            icon: LucideIcons.circleCheck,
            label: 'PAGO EXACTO',
            description: 'Registra ${amount.toCop} en efectivo, sin escribir monto.',
            color: AppColors.primary,
            onTap: onExactCash,
          ),
        ],
      ),
    );
  }
}

class _MethodTile extends StatelessWidget {
  const _MethodTile({
    required this.icon,
    required this.label,
    required this.description,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String description;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.35), width: 1.5),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: _sheetStyle(15, FontWeight.w900, color)),
                  Text(
                    description,
                    style: _sheetStyle(12.5, FontWeight.w400,
                        Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

TextStyle _sheetStyle(double size, FontWeight w, Color color,
        {double? height}) =>
    TextStyle(
      fontFamily: 'Nunito',
      fontSize: size,
      fontWeight: w,
      color: color,
      height: height ?? 1.4,
    );

// ── Error state ──────────────────────────────────────────────────────────────

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'Error al cargar la cuenta: $error',
          style: AppTextStyles.bodyMedium.copyWith(color: AppColors.statusRed),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

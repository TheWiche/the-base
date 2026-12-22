import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/settings/bar_settings_provider.dart';
import '../../../../core/settings/category_order_provider.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/pwa_page_header.dart';
import '../../../../core/widgets/pwa_sheet.dart';
import '../../../../core/widgets/receipt_widgets.dart';
import '../../../orders/domain/entities/order_item_entity.dart';
import '../../../orders/presentation/providers/order_providers.dart';
import '../../../orders/presentation/widgets/factura_sheet.dart';
import '../../../tables/domain/entities/table_session_entity.dart';
import '../../domain/entities/billing_selection.dart';
import '../../domain/entities/payment_receipt_entity.dart';
import '../providers/payment_providers.dart';
import '../widgets/billing_bottom_bar.dart';
import '../widgets/billing_receipt.dart';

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
    final selectedSubtotal = unpaid.fold<int>(0, (s, i) => s + i.price * (valid[i.id] ?? 0));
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
            onBack: () =>
                context.canPop() ? context.pop() : context.go('/tables/$sessionId/orders'),
            // Customers may see this screen: the nickname stays on the waiter's side.
            title: session == null ? 'Cobrar' : 'Cobrar — Mesa ${session.tableNumber}',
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
              error: (e, _) => BillingErrorBody(error: e),
              data: (items) {
                final unpaid = items.where((i) => !i.isCancelled && !i.isPaid).toList()
                  ..sort((a, b) => a.orderedAt.compareTo(b.orderedAt));

                return BillingReceipt(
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
          final unpaid = items.where((i) => !i.isCancelled && !i.isPaid).toList();
          final target = _targetFor(unpaid, selection, finSummary.pendingBalance);
          final selectedCount = _validSelection(unpaid, selection).length;
          final targetAmount = selectedCount > 0 ? target.amount : finSummary.pendingBalance;

          return BillingBottomBar(
            selectedCount: selectedCount,
            targetAmount: targetAmount,
            pendingBalance: finSummary.pendingBalance,
            recordingExact: _recordingExact,
            onSelectAll: () => ref
                .read(billingSelectionProvider(sessionId).notifier)
                .selectAll({for (final i in unpaid) i.id: i.quantity}),
            onClearAll: () => ref.read(billingSelectionProvider(sessionId).notifier).clearAll(),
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
      builder: (ctx) => BillingPaymentMethodContent(
        amount: target.amount,
        selectedCount: selectedCount,
        hasUnpaid: hasUnpaid,
        onPickMethod: (method, payer, tip) {
          Navigator.of(ctx).pop();
          _navigateToPayment(method: method, target: target, payerName: payer, tip: tip);
        },
        onExactCash: (payer, tip) {
          Navigator.of(ctx).pop();
          _recordExactCash(target, payerName: payer, tip: tip);
        },
      ),
    );
  }

  void _navigateToPayment({
    required PaymentMethod method,
    required _PaymentTarget target,
    String payerName = '',
    int tip = 0,
  }) {
    if (_recordingExact || target.amount <= 0) return;
    final args = PaymentNavigationArgs(
      sessionId: sessionId,
      selectedItemIds: target.itemIds,
      selectedQuantities: target.quantities,
      billSubtotal: target.amount,
      isGeneralAdvance: target.isGeneralAdvance,
      payerName: payerName.isEmpty ? null : payerName,
      tip: tip,
    );
    final path =
        method == PaymentMethod.cash ? '/billing/$sessionId/cash' : '/billing/$sessionId/transfer';
    context.push(path, extra: args);
  }

  /// Pago exacto: efectivo por el total sin escribir monto.
  Future<void> _recordExactCash(
    _PaymentTarget target, {
    String payerName = '',
    int tip = 0,
  }) async {
    if (_recordingExact || target.amount <= 0) return;
    setState(() => _recordingExact = true);
    // El toast debe salir aunque esta pantalla se cierre al saldar la cuenta.
    final toastOverlay = Overlay.of(context, rootOverlay: true);
    final amount = target.amount;
    try {
      final failure = await ref.read(paymentNotifierProvider.notifier).recordPayment(
            RecordPaymentParams(
              tableSessionId: sessionId,
              selectedItemIds: target.itemIds,
              selectedQuantities: target.quantities,
              amountPaid: amount,
              billSubtotal: amount,
              paymentMethod: PaymentMethod.cash,
              isGeneralAdvance: target.isGeneralAdvance,
              note: payerName.isEmpty ? null : payerName,
              tip: tip,
            ),
          );
      if (failure != null) {
        AppToast.errorOn(toastOverlay, failure.message);
        return;
      }
      if (mounted) {
        ref.read(billingSelectionProvider(sessionId).notifier).clearAll();
      }
      AppToast.successOn(
        toastOverlay,
        'Pago exacto registrado: ${amount.toCop}',
      );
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
      builder: (ctx) => BillingUnitStepperContent(
        item: item,
        initialQty: selection.quantityOf(item.id).clamp(1, item.quantity),
        onConfirm: (qty) {
          HapticFeedback.mediumImpact();
          Navigator.of(ctx).pop();
          ref.read(billingSelectionProvider(sessionId).notifier).setQuantity(item.id, qty);
        },
      ),
    );
  }
}

// ── Recibo de cobro ──────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import 'package:share_plus/share_plus.dart';

import '../../../../core/errors/result.dart';
import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/settings/bar_settings_provider.dart';
import '../../../../core/settings/category_order_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/pwa_formatters.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/master_ticket_view.dart';
import '../../../../core/widgets/pwa_page_header.dart';
import '../../../../core/widgets/receipt_widgets.dart';
import '../../../orders/domain/entities/order_item_entity.dart';
import '../../../orders/presentation/providers/order_providers.dart';
import '../../../orders/presentation/widgets/receipt_view.dart';
import '../../../payments/domain/payment_history.dart';
import '../../../payments/presentation/providers/payment_providers.dart';
import '../../domain/entities/table_session_entity.dart';
import '../widgets/history_agrupado_view.dart';
import '../widgets/history_chrome.dart';
import '../widgets/history_cronologico_view.dart';
import '../widgets/payment_history_view.dart';
import '../widgets/reopen_table_dialog.dart';

/// Detalle de una mesa cerrada (`TableHistoryDetailScreen` de la PWA): tiquete
/// de solo lectura en modo agrupado o cronológico, con copiar factura y
/// reabrir mesa por error de cobro.
class TableHistoryDetailScreen extends ConsumerStatefulWidget {
  const TableHistoryDetailScreen({super.key, required this.sessionId});

  final int sessionId;

  @override
  ConsumerState<TableHistoryDetailScreen> createState() => _TableHistoryDetailScreenState();
}

class _TableHistoryDetailScreenState extends ConsumerState<TableHistoryDetailScreen> {
  int _mode = 0; // 0 = Agrupado, 1 = Cronológico, 2 = Pagos

  void _back() => context.canPop() ? context.pop() : context.go('/tables/historial');

  Future<void> _share(
    TableSessionEntity session,
    List<OrderItemEntity> items,
    int totalAccount,
    int totalPaid,
    PaymentHistory paymentHistory,
  ) async {
    if (_mode == 2) {
      final text = paymentHistoryText(paymentHistory, money: (v) => v.toCop, time: formatTimeHHmm);
      await Share.share(
        '${ref.read(barNameProvider)} · Mesa ${session.tableNumber}\n$text',
        subject: 'Pagos Mesa ${session.tableNumber}',
      );
      return;
    }
    final base = buildReceiptText(
      barName: ref.read(barNameProvider),
      tableNumber: session.tableNumber,
      apodo: session.apodo,
      openedAt: session.openedAt,
      items: items,
      grouped: _mode == 0,
    );
    final code = session.verificationCode;
    final extra = [
      '------------------------------',
      'TOTAL CUENTA: ${totalAccount.toCop}',
      'TOTAL PAGADO: ${totalPaid.toCop}',
      if (code != null && code.isNotEmpty) 'FACTURA: #$code',
      'ESTADO: CERRADA Y LIQUIDADA',
    ].join('\n');
    await Share.share('$base\n$extra', subject: 'Factura Mesa ${session.tableNumber}');
  }

  void _askReopen(TableSessionEntity session) {
    final overlay = Overlay.of(context, rootOverlay: true);
    final router = GoRouter.of(context);
    showReopenTableDialog(
      context,
      tableNumber: session.tableNumber,
      onConfirm: () async {
        final result = await ref.read(orderRepositoryProvider).reactivateSession(session.id);
        if (result case Err(:final failure)) {
          AppToast.errorOn(overlay, failure.message);
          return false;
        }
        AppToast.successOn(overlay, 'Mesa ${session.tableNumber} reabierta');
        router.go('/tables');
        return true;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final sessionAsync = ref.watch(sessionByIdProvider(widget.sessionId));
    final items = ref.watch(tableOrderProvider(widget.sessionId)).valueOrNull ?? const [];
    final payments = ref.watch(sessionPaymentsProvider(widget.sessionId)).valueOrNull ?? const [];
    final barName = ref.watch(barNameProvider);
    final categoryOrder = ref.watch(categoryOrderProvider);
    final scheme = Theme.of(context).colorScheme;

    if (sessionAsync.isLoading) {
      return Scaffold(
        body: Column(
          children: [
            PwaPageHeader(title: 'Detalle de Mesa', onBack: _back),
            const Padding(
              padding: EdgeInsets.all(32),
              child: Opacity(opacity: 0.6, child: Text('Cargando factura...')),
            ),
          ],
        ),
      );
    }

    final session = sessionAsync.valueOrNull;
    if (session == null) {
      return Scaffold(
        body: Column(
          children: [
            PwaPageHeader(title: 'Mesa no encontrada', onBack: _back),
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('La sesión solicitada no existe o fue eliminada.'),
            ),
          ],
        ),
      );
    }

    final apodo = session.apodo?.trim();
    final hasApodo = apodo != null && apodo.isNotEmpty;
    final active = items.where((i) => !i.isCancelled);
    final totalAccount = active.fold<int>(0, (s, i) => s + i.lineTotal);
    final totalPaid = payments.fold<int>(0, (s, p) => s + p.netReceived);
    final paymentHistory = buildPaymentHistory(items, payments, categoryOrder);

    return Scaffold(
      body: Column(
        children: [
          PwaPageHeader(
            title: hasApodo ? apodo : 'Mesa ${session.tableNumber}',
            subtitle: hasApodo ? 'Mesa ${session.tableNumber} · Cerrada' : 'Mesa cerrada',
            onBack: _back,
            actions: [
              PwaHeaderIconButton(
                icon: LucideIcons.copy,
                tooltip: 'Compartir o copiar factura',
                size: 19,
                onTap: () => _share(session, items, totalAccount, totalPaid, paymentHistory),
              ),
              PwaHeaderIconButton(
                icon: LucideIcons.rotateCcw,
                tooltip: 'Reabrir mesa (error de cobro)',
                size: 19,
                onTap: () => _askReopen(session),
              ),
            ],
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 112),
              children: [
                PillToggle(
                  options: ['Agrupado', 'Cronológico', 'Pagos (${payments.length})'],
                  selectedIndex: _mode,
                  onChanged: (i) => setState(() => _mode = i),
                ),
                const SizedBox(height: 16),
                MasterTicketView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      HistoryReceiptHeader(barName: barName, session: session),
                      const DashedDivider(padding: EdgeInsets.symmetric(vertical: 12)),
                      if (_mode == 2)
                        PaymentHistoryView(history: paymentHistory)
                      else if (_mode == 0)
                        HistoryAgrupadoView(
                          items: items,
                          payments: payments,
                          categoryOrder: categoryOrder,
                        )
                      else
                        HistoryCronologicoView(
                          events: buildHistoryTimeline(session, items, payments),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: () => _askReopen(session),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: scheme.surface,
                      foregroundColor: AppColors.primary,
                      side: BorderSide(color: scheme.outline),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(LucideIcons.rotateCcw, size: 17),
                    label: const Text(
                      'Reabrir mesa (error de cobro)',
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

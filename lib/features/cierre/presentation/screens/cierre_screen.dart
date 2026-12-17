import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import 'package:share_plus/share_plus.dart';

import '../../../../core/errors/result.dart';
import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/master_ticket_view.dart';
import '../../../../core/widgets/pwa_page_header.dart';
import '../../../base_management/domain/entities/base_transaction_entity.dart';
import '../../../base_management/domain/entities/wallet_summary.dart';
import '../../../dashboard/presentation/providers/dashboard_providers.dart';
import '../../../orders/presentation/providers/order_providers.dart';
import '../../domain/entities/shift_report.dart';
import '../providers/cierre_providers.dart';
import '../widgets/blockers_list.dart';
import '../widgets/cash_accounts_card.dart';
import '../widgets/confirm_cierre_dialog.dart';
import '../widgets/shift_report_card.dart';

/// Cierre del Día (`CierreScreen` de la PWA).
///
/// ── Cierre Blindado ──────────────────────────────────────────────────────────
/// [cierreValidationProvider] computa los bloqueos reactivamente (turno sin
/// iniciar, pedidos en el Radar, mesas abiertas, transferencias sin legalizar).
/// Mientras exista alguno —o falte cargar algún dato— el cierre sigue bloqueado.
///
/// ── Cierre atómico ───────────────────────────────────────────────────────────
/// "Finalizar jornada" no envía datos de la pantalla: el repositorio vuelve a
/// leer todo y valida dentro de la misma transacción donde guarda el snapshot y
/// borra lo operativo. Aquí solo hay un candado para el doble toque.
class CierreScreen extends ConsumerStatefulWidget {
  const CierreScreen({super.key});

  @override
  ConsumerState<CierreScreen> createState() => _CierreScreenState();
}

class _CierreScreenState extends ConsumerState<CierreScreen> {
  bool _finalizing = false;

  @override
  Widget build(BuildContext context) {
    final validation = ref.watch(cierreValidationProvider);
    final summary = ref.watch(enrichedWalletSummaryProvider).valueOrNull;
    final report = ref.watch(shiftReportProvider).valueOrNull;

    // Never evaluate blockers (or let the user finalize) on half-loaded data.
    if (summary == null || report == null || validation.isLoading) {
      return const Scaffold(
        body: Center(
          child: SizedBox(
            width: 32,
            height: 32,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: AppColors.primary,
            ),
          ),
        ),
      );
    }

    final canClose = validation.canClose;

    return Scaffold(
      body: Column(
        children: [
          PwaPageHeader(
            title: 'Cierre del Día',
            actions: [
              PwaHeaderIconButton(
                icon: LucideIcons.history,
                tooltip: 'Historial de turnos',
                size: 20,
                onTap: () => context.push('/cierre/historial'),
              ),
              PwaHeaderIconButton(
                icon: LucideIcons.share2,
                tooltip: 'Exportar turno',
                size: 19,
                onTap: () => _shareShift(summary, report),
              ),
              _StatusBadge(canClose: canClose),
            ],
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!canClose)
                    BlockersList(blockers: validation.blockers)
                  else ...[
                    const _UnlockedBanner(),
                    const SizedBox(height: 16),
                    MasterTicketView(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: ShiftReportCard(report: report),
                      ),
                    ),
                    const SizedBox(height: 16),
                    CashAccountsCard(summary: summary),
                  ],
                  const SizedBox(height: 24),
                  _FinalizarButton(
                    canClose: canClose,
                    onPressed: canClose && !_finalizing
                        ? () => _openConfirm(summary, report)
                        : null,
                  ),
                  if (!canClose)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'Resuelve los bloqueos antes de finalizar la jornada',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.statusOrange,
                        ),
                      ),
                    ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _shareShift(WalletSummary summary, ShiftReport report) {
    final now = DateTime.now();
    final dateStr =
        '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';
    const rule = '──────────────────────────────';
    final lines = [
      '📊 Resumen de Turno — $dateStr',
      rule,
      ...buildShiftReportLines(report),
      rule,
      'Deuda con caja:       ${summary.totalDebt.toCop}',
      'Efectivo esperado:    ${summary.expectedCashInHand.toCop}',
      'Saldo disponible:     ${summary.availableBalance.toCop}',
      rule,
      'Generado con The Base 🍺',
    ];
    Share.share(lines.join('\n'), subject: 'Resumen de Turno — $dateStr');
  }

  Future<void> _openConfirm(WalletSummary summary, ShiftReport report) async {
    final closedSessions = await ref.read(closedSessionsProvider.future);
    if (!mounted) return;

    final today = DateTime.now();
    final startOfDay = DateTime(today.year, today.month, today.day);
    final mesasHoy =
        closedSessions.where((s) => !s.openedAt.isBefore(startOfDay)).length;
    final incrementCount = summary.transactions
        .where((t) => t.type == TransactionType.increase)
        .length;

    final router = GoRouter.of(context);

    final done = await showConfirmCierreDialog(
      context: context,
      mesasHoy: mesasHoy,
      incrementCount: incrementCount,
      report: report,
      summary: summary,
      onConfirm: _finalize,
    );
    if (done) router.go('/');
  }

  /// Runs the atomic closing. Returns true on success.
  Future<bool> _finalize() async {
    // Plain-field lock: widget state is too slow to stop a rapid double tap.
    if (_finalizing) return false;
    _finalizing = true;
    try {
      final result = await ref.read(finalizeShiftUseCaseProvider).call();
      // The toast goes to the root overlay, so it outlives this screen.
      if (!mounted) return result.isOk;
      switch (result) {
        case Ok():
          AppToast.success(
            context,
            'Jornada finalizada con éxito. ¡Hasta el próximo turno!',
          );
          return true;
        case Err(:final failure):
          AppToast.error(context, failure.message);
          return false;
      }
    } finally {
      _finalizing = false;
    }
  }
}

// ── Header badge ─────────────────────────────────────────────────────────────

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.canClose});

  final bool canClose;

  @override
  Widget build(BuildContext context) {
    final color = canClose ? AppColors.statusGreen : AppColors.statusRed;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(canClose ? LucideIcons.lockOpen : LucideIcons.lock,
              size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            canClose ? 'LIBRE' : 'BLOQUEADO',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 10,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.8,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _UnlockedBanner extends StatelessWidget {
  const _UnlockedBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.statusGreen.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.statusGreen.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.badgeCheck, size: 28, color: AppColors.statusGreen),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Cierre Desbloqueado',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.statusGreen,
                  ),
                ),
                Text(
                  'Sin pedidos pendientes, mesas abiertas ni transferencias sin legalizar.',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 12.5,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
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

class _FinalizarButton extends StatelessWidget {
  const _FinalizarButton({required this.canClose, required this.onPressed});

  final bool canClose;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final disabled = dark ? AppColors.darkDisabled : AppColors.lightDisabled;
    return Opacity(
      opacity: onPressed == null ? 0.45 : 1,
      child: SizedBox(
        height: 52,
        child: FilledButton.icon(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: canClose ? AppColors.statusGreen : disabled,
            disabledBackgroundColor: canClose ? AppColors.statusGreen : disabled,
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: Icon(
            canClose ? LucideIcons.circleCheck : LucideIcons.lock,
            size: 19,
          ),
          label: const Text(
            'FINALIZAR JORNADA',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
        ),
      ),
    );
  }
}

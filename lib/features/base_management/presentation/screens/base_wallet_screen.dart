import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/settings/financial_settings_provider.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/pwa_dialog.dart';
import '../../../dashboard/presentation/providers/dashboard_providers.dart';
import '../providers/base_wallet_providers.dart';
import '../widgets/decrease_base_sheet.dart';
import '../widgets/increase_confirmation_dialog.dart';
import '../widgets/settle_liquor_sheet.dart';
import '../widgets/wallet_dashboard.dart';
import '../widgets/wallet_states.dart';

/// The waiter's financial home screen — their primary reference point for the shift.
///
/// ── Three render states ───────────────────────────────────────────────────────
///   1. Loading  → spinner while Isar hydrates on first launch.
///   2. No-shift → "Iniciar Turno" prompt when no initial base exists.
///   3. Active   → full dashboard with metrics, CTA, and transaction log.
///
/// ── Interaction model ─────────────────────────────────────────────────────────
/// All write actions go through [BaseWalletNotifier]. Results are surfaced as
/// SnackBars. The Isar reactive stream automatically refreshes the UI.
class BaseWalletScreen extends ConsumerStatefulWidget {
  const BaseWalletScreen({super.key});

  @override
  ConsumerState<BaseWalletScreen> createState() => _BaseWalletScreenState();
}

class _BaseWalletScreenState extends ConsumerState<BaseWalletScreen> {
  bool _isActionLoading = false;

  // ── Actions ────────────────────────────────────────────────────────────────

  Future<void> _handleIniciarTurno() async {
    final amount = ref.read(financialSettingsProvider).baseAmount;
    setState(() => _isActionLoading = true);
    final failure = await ref.read(baseWalletProvider.notifier).initializeShift();
    if (!mounted) return;
    setState(() => _isActionLoading = false);

    if (failure != null) {
      _showError(failure.message);
    } else {
      _showSuccess('Turno iniciado. Base: ${amount.toCop}');
    }
  }

  Future<void> _handleRequestIncrease() async {
    final amount = ref.read(financialSettingsProvider).incrementStep;
    final confirmed = await _showIncreaseConfirmation(amount);
    if (!confirmed || !mounted) return;

    setState(() => _isActionLoading = true);
    final failure = await ref.read(baseWalletProvider.notifier).requestIncrease();
    if (!mounted) return;
    setState(() => _isActionLoading = false);

    if (failure != null) {
      _showError(failure.message);
    } else {
      _showSuccess('Incremento registrado: +${amount.toCop}');
    }
  }

  Future<void> _handleRequestDecrease() async {
    final summary = ref.read(baseWalletProvider).valueOrNull;
    final maxAllowed = summary?.netIncreases ?? 0;
    if (maxAllowed <= 0) {
      _showError('No tienes incrementos registrados para descargar.');
      return;
    }

    final amount = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => WalletDecreaseBaseSheet(maxAllowed: maxAllowed),
    );

    if (amount == null || amount <= 0 || !mounted) return;

    setState(() => _isActionLoading = true);
    final failure = await ref.read(baseWalletProvider.notifier).requestDecrease(amount: amount);
    if (!mounted) return;
    setState(() => _isActionLoading = false);

    if (failure != null) {
      _showError(failure.message);
    } else {
      _showSuccess('Reducción registrada: −${amount.toCop}');
    }
  }

  Future<void> _handleSettleLiquorDebt() async {
    final summary = ref.read(baseWalletProvider).valueOrNull;
    if (summary == null || summary.totalLiquorDebt <= 0) {
      _showError('No tienes deuda de licor pendiente por liquidar.');
      return;
    }

    final result = await showModalBottomSheet<WalletLiquorSettlementResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => WalletSettleLiquorSheet(summary: summary),
    );

    if (result == null || result.amount <= 0 || !mounted) return;

    setState(() => _isActionLoading = true);
    final failure = await ref
        .read(baseWalletProvider.notifier)
        .recordLiquorSettlement(amount: result.amount, note: result.note);
    if (!mounted) return;
    setState(() => _isActionLoading = false);

    if (failure != null) {
      _showError(failure.message);
    } else {
      _showSuccess(
        'Pago en caja registrado: −${result.amount.toCop}. Deuda de licor actualizada.',
      );
    }
  }

  Future<bool> _showIncreaseConfirmation(int amount) async {
    return await showPwaDialog<bool>(
          context: context,
          builder: (ctx) => WalletIncreaseConfirmationDialog(
            amount: amount,
            onConfirm: () => Navigator.of(ctx).pop(true),
            onCancel: () => Navigator.of(ctx).pop(false),
          ),
        ) ??
        false;
  }

  /// Success needs no notice: the numbers on screen change, so just a tap of feedback.
  void _showSuccess(String message) => HapticFeedback.lightImpact();

  void _showError(String message) => AppToast.error(context, message);

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // Enriched summary includes verified transfers, tips, and served item totals
    // so Available Balance and Net Profit reflect real payment data.
    final walletAsync = ref.watch(enrichedWalletSummaryProvider);
    final financial = ref.watch(financialSettingsProvider);

    return Scaffold(
      body: walletAsync.when(
        loading: () => const WalletLoadingBody(),
        error: (error, _) => WalletErrorBody(
          message: error.toString(),
          onRetry: () => ref.invalidate(baseWalletProvider),
        ),
        data: (summary) => summary.hasInitialBase
            ? WalletActiveDashboard(
                summary: summary,
                isActionLoading: _isActionLoading,
                incrementStep: financial.incrementStep,
                onRequestIncrease: _handleRequestIncrease,
                onRequestDecrease: _handleRequestDecrease,
                onSettleLiquorDebt: _handleSettleLiquorDebt,
              )
            : WalletNoShiftBody(
                isLoading: _isActionLoading,
                baseAmount: financial.baseAmount,
                onIniciarTurno: _handleIniciarTurno,
              ),
      ),
    );
  }
}

// ── Loading state ──────────────────────────────────────────────────────────────

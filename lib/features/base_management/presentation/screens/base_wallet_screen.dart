import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../domain/entities/base_transaction_entity.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/settings/financial_settings_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/animated_amount.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/receipt_widgets.dart';
import '../../../dashboard/presentation/providers/dashboard_providers.dart';
import '../../domain/entities/wallet_summary.dart';
import '../providers/base_wallet_providers.dart';
import '../widgets/financial_metric_card.dart';
import '../widgets/incremento_button.dart';
import '../widgets/transaction_log_tile.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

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
    final failure =
        await ref.read(baseWalletProvider.notifier).initializeShift();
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
    final failure =
        await ref.read(baseWalletProvider.notifier).requestIncrease();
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
      builder: (ctx) => _DecreaseBaseSheet(maxAllowed: maxAllowed),
    );

    if (amount == null || amount <= 0 || !mounted) return;

    setState(() => _isActionLoading = true);
    final failure = await ref
        .read(baseWalletProvider.notifier)
        .requestDecrease(amount: amount);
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

    final result = await showModalBottomSheet<_LiquorSettlementResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _SettleLiquorSheet(summary: summary),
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
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => _IncreaseConfirmationDialog(
            amount: amount,
            onConfirm: () => Navigator.of(ctx).pop(true),
            onCancel: () => Navigator.of(ctx).pop(false),
          ),
        ) ??
        false;
  }

  void _showSuccess(String message) => AppToast.success(context, message);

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
        loading: () => const _LoadingBody(),
        error: (error, _) => _ErrorBody(
          message: error.toString(),
          onRetry: () => ref.invalidate(baseWalletProvider),
        ),
        data: (summary) => summary.hasInitialBase
            ? _ActiveDashboard(
                summary: summary,
                isActionLoading: _isActionLoading,
                incrementStep: financial.incrementStep,
                onRequestIncrease: _handleRequestIncrease,
                onRequestDecrease: _handleRequestDecrease,
                onSettleLiquorDebt: _handleSettleLiquorDebt,
              )
            : _NoShiftBody(
                isLoading: _isActionLoading,
                baseAmount: financial.baseAmount,
                onIniciarTurno: _handleIniciarTurno,
              ),
      ),
    );
  }
}

// ── Loading state ──────────────────────────────────────────────────────────────

class _LoadingBody extends StatelessWidget {
  const _LoadingBody();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: CircularProgressIndicator(color: AppColors.brand),
    );
  }
}

// ── Error state ────────────────────────────────────────────────────────────────

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.pagePaddingH),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.circleAlert,
                color: AppColors.statusRed, size: 64),
            const SizedBox(height: AppDimensions.space16),
            Text(AppStrings.errorGeneric,
                style: AppTextStyles.headlineSmall,
                textAlign: TextAlign.center),
            const SizedBox(height: AppDimensions.space8),
            Text(message,
                style: AppTextStyles.bodySmall,
                textAlign: TextAlign.center),
            const SizedBox(height: AppDimensions.space24),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(LucideIcons.refreshCw),
              label: const Text(AppStrings.actionRetry),
            ),
          ],
        ),
      ),
    );
  }
}

// ── No-shift state ─────────────────────────────────────────────────────────────

class _NoShiftBody extends StatelessWidget {
  const _NoShiftBody({
    required this.isLoading,
    required this.baseAmount,
    required this.onIniciarTurno,
  });

  final bool isLoading;
  final int baseAmount;
  final VoidCallback onIniciarTurno;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          children: [
            // Acceso a Configuración sin necesidad de turno activo.
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                tooltip: 'Configuración',
                onPressed: () => context.push('/settings'),
                icon: const Icon(LucideIcons.settings, size: 21),
                color: scheme.onSurface,
              ),
            ),
            const Spacer(),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 112,
                    height: 112,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      LucideIcons.wallet,
                      color: AppColors.primary,
                      size: 58,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Sin turno activo',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      height: 1.33,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Inicia tu turno para activar la billetera y comenzar a tomar pedidos.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 15,
                      height: 1.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
            IniciarTurnoButton(
              isLoading: isLoading,
              amount: baseAmount,
              onPressed: onIniciarTurno,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Active dashboard ───────────────────────────────────────────────────────────

class _ActiveDashboard extends StatefulWidget {
  const _ActiveDashboard({
    required this.summary,
    required this.isActionLoading,
    required this.incrementStep,
    required this.onRequestIncrease,
    required this.onRequestDecrease,
    required this.onSettleLiquorDebt,
  });

  final WalletSummary summary;
  final bool isActionLoading;
  final int incrementStep;
  final VoidCallback onRequestIncrease;
  final VoidCallback onRequestDecrease;
  final VoidCallback onSettleLiquorDebt;

  @override
  State<_ActiveDashboard> createState() => _ActiveDashboardState();
}

class _ActiveDashboardState extends State<_ActiveDashboard>
{
  int _tabIndex = 0; // 0 = Resumen, 1 = Movimientos
  final _scrollController = ScrollController();

  void _setTab(int i) {
    setState(() => _tabIndex = i);
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final summary = widget.summary;
    final txs = summary.sortedTransactions;

    return ListView(
      controller: _scrollController,
      padding: EdgeInsets.zero,
      children: [
        _WalletHeader(
          summary: summary,
          tabIndex: _tabIndex,
          onTab: _setTab,
        ),
        if (_tabIndex == 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (summary.availableBalance < 0) ...[
                  _NegativeBalanceAlert(onTap: widget.onRequestIncrease),
                  const SizedBox(height: 16),
                ],
                MetricCardRow(
                  left: FinancialMetricCard(
                    label: 'Base del Mesero',
                    amount: summary.baseCapital,
                    accentColor: AppColors.primary,
                    icon: LucideIcons.piggyBank,
                    subtitle: 'Capital comprometido',
                  ),
                  right: FinancialMetricCard(
                    label: 'Deuda Total',
                    amount: summary.totalDebt,
                    accentColor: AppColors.statusRed,
                    icon: LucideIcons.receiptText,
                    subtitle: 'Lo que debes al local',
                  ),
                ),
                if (summary.totalLiquorDebt > 0) ...[
                  const SizedBox(height: 16),
                  FinancialMetricCard(
                    label: 'Deuda por Licor',
                    amount: summary.totalLiquorDebt,
                    accentColor: AppColors.statusPurple,
                    icon: LucideIcons.wine,
                    subtitle: 'Agregado a deuda — no descuenta del saldo',
                  ),
                  const SizedBox(height: 10),
                  Opacity(
                    opacity: widget.isActionLoading ? 0.5 : 1,
                    child: Material(
                      color: AppColors.statusPurple,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: widget.isActionLoading
                            ? null
                            : () {
                                HapticFeedback.lightImpact();
                                widget.onSettleLiquorDebt();
                              },
                        child: const SizedBox(
                          height: 52,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(LucideIcons.wallet, size: 18, color: Colors.white),
                              SizedBox(width: 8),
                              Text(
                                'Pagar / Liquidar Botella en Caja',
                                style: TextStyle(
                                  fontFamily: 'Nunito',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                IncrementoButton(
                  isLoading: widget.isActionLoading,
                  isEnabled: summary.canRequestIncrease,
                  amount: widget.incrementStep,
                  onPressed: widget.onRequestIncrease,
                ),
                const SizedBox(height: 10),
                _DecrementoButton(
                  isLoading: widget.isActionLoading,
                  isEnabled: summary.canRequestDecrease,
                  onPressed: widget.onRequestDecrease,
                ),
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
            child: txs.isEmpty
                ? const _EmptyTransactions()
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${summary.transactions.length} movimiento(s) en este turno',
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          height: 1.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: scheme.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: scheme.outline),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (var i = 0; i < txs.length; i++)
                              TransactionLogTile(
                                transaction: txs[i],
                                showDivider: i < txs.length - 1,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        SizedBox(height: isDark ? 24 : 24),
      ],
    );
  }
}

// ── Wallet header (AppBar expanded content) ────────────────────────────────────

class _WalletHeader extends StatelessWidget {
  const _WalletHeader({
    required this.summary,
    required this.tabIndex,
    required this.onTab,
  });

  final WalletSummary summary;
  final int tabIndex;
  final ValueChanged<int> onTab;

  /// Encabezado estático igual al de la PWA (título + reportes, saldo,
  /// estado y selector Resumen/Movimientos).
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1F21) : null,
        gradient: isDark ? null : AppColors.lightHeaderGradient,
        border: Border(bottom: BorderSide(color: scheme.outline)),
      ),
      padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'The Base',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  height: 1.5,
                  color: scheme.onSurface,
                ),
              ),
              Transform.translate(
                offset: const Offset(8, 0),
                child: IconButton(
                  tooltip: 'Reportes',
                  padding: const EdgeInsets.all(8),
                  constraints: const BoxConstraints(),
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: Icon(LucideIcons.chartColumn, size: 21, color: scheme.onSurface),
                  onPressed: () => context.push('/reportes'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'SALDO DISPONIBLE',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 11,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.2,
              height: 1.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: AnimatedAmount(
                  amount: summary.availableBalance,
                  style: TextStyle(
                    fontFamily: 'SpaceMono',
                    fontSize: 34,
                    fontWeight: FontWeight.w700,
                    height: 1.0,
                    color: summary.isSolvent ? scheme.onSurface : AppColors.statusRed,
                  ),
                  duration: const Duration(milliseconds: 160),
                ),
              ),
              const SizedBox(width: 12),
              _SolvencyBadge(isSolvent: summary.isSolvent),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Turno activo • ${summary.transactions.length} movimientos',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              height: 1.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          PillToggle(
            options: const ['Resumen', 'Movimientos'],
            selectedIndex: tabIndex,
            onChanged: onTab,
          ),
        ],
      ),
    );
  }
}

// ── Solvency status badge ──────────────────────────────────────────────────────

class _SolvencyBadge extends StatelessWidget {
  const _SolvencyBadge({required this.isSolvent});

  final bool isSolvent;

  @override
  Widget build(BuildContext context) {
    final color = isSolvent ? AppColors.statusGreen : AppColors.statusRed;
    final label = isSolvent ? 'POSITIVO' : 'EN DEUDA';
    final icon = isSolvent ? LucideIcons.circleCheck : LucideIcons.triangleAlert;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 11,
              fontWeight: FontWeight.w800,
              height: 1.5,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Empty transaction state ────────────────────────────────────────────────────

class _EmptyTransactions extends StatelessWidget {
  const _EmptyTransactions();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Opacity(
      opacity: 0.6,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: Column(
            children: [
              Icon(LucideIcons.receiptText, size: 42, color: scheme.onSurface),
              const SizedBox(height: 8),
              Text(
                'Sin movimientos aún',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  height: 1.5,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Negative Balance Alert ───────────────────────────────────────────────────

class _NegativeBalanceAlert extends StatelessWidget {
  const _NegativeBalanceAlert({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.statusRed.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppColors.statusRed.withValues(alpha: 0.4),
              width: 1.5,
            ),
          ),
          child: const Row(
            children: [
              Icon(LucideIcons.triangleAlert, size: 24, color: AppColors.statusRed),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Saldo Negativo',
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        height: 1.5,
                        color: AppColors.statusRed,
                      ),
                    ),
                    Text(
                      '¿Subiste de base en caja y olvidaste anotarla? Toca aquí para registrar aumento',
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 12,
                        height: 1.5,
                        color: AppColors.statusRed,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Decrement button ───────────────────────────────────────────────────────────

class _DecrementoButton extends StatelessWidget {
  const _DecrementoButton({
    required this.onPressed,
    this.isLoading = false,
    this.isEnabled = true,
  });

  final VoidCallback onPressed;
  final bool isLoading;
  final bool isEnabled;

  @override
  Widget build(BuildContext context) {
    final canTap = isEnabled && !isLoading;
    return Opacity(
      opacity: canTap ? 1.0 : 0.35,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: canTap
            ? () {
                HapticFeedback.lightImpact();
                onPressed();
              }
            : null,
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.statusOrange, width: 1.5),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(LucideIcons.trendingDown, size: 20, color: AppColors.statusOrange),
              SizedBox(width: 8),
              Text(
                'BAJAR BASE A CAJA',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.statusOrange,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Increase confirmation dialog ───────────────────────────────────────────────

class _IncreaseConfirmationDialog extends StatelessWidget {
  const _IncreaseConfirmationDialog({
    required this.amount,
    required this.onConfirm,
    required this.onCancel,
  });

  final int amount;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final time =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    return AlertDialog(
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimensions.cardBorderRadius),
        side: BorderSide(color: Theme.of(context).colorScheme.outline),
      ),
      icon: const Icon(
        LucideIcons.trendingUp,
        color: AppColors.primary,
        size: AppDimensions.iconXl,
      ),
      title: Text(
        '¿Confirmar Incremento?',
        style: AppTextStyles.headlineSmall.copyWith(color: Theme.of(context).colorScheme.onSurface),
        textAlign: TextAlign.center,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Se agregarán ${amount.toCop} a tu base.\nEsta acción quedará registrada con la hora exacta.',
            style: AppTextStyles.bodyMedium.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppDimensions.space16),
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppDimensions.space12, vertical: AppDimensions.space10),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(LucideIcons.clock, color: AppColors.primary, size: 16),
                const SizedBox(width: 8),
                Text(
                  time,
                  style: AppTextStyles.mono.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.space20),
          SizedBox(
            height: AppDimensions.buttonHeightMd,
            child: FilledButton(
              onPressed: () {
                HapticFeedback.mediumImpact();
                onConfirm();
              },
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                ),
              ),
              child: Text(
                AppStrings.actionConfirm,
                style: AppTextStyles.labelLarge.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppDimensions.space4),
          TextButton(
            onPressed: onCancel,
            child: Text(
              AppStrings.actionCancel,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
      actions: const [],
    );
  }
}

// ── Decrease Base Bottom Sheet ─────────────────────────────────────────────────

class _DecreaseBaseSheet extends StatefulWidget {
  const _DecreaseBaseSheet({required this.maxAllowed});

  final int maxAllowed;

  @override
  State<_DecreaseBaseSheet> createState() => _DecreaseBaseSheetState();
}

class _DecreaseBaseSheetState extends State<_DecreaseBaseSheet> {
  late final TextEditingController _controller;
  int _amount = 0;

  static const List<int> _quickAmounts = [
    100000,
    200000,
    300000,
    400000,
    500000,
  ];

  @override
  void initState() {
    super.initState();
    final initial = widget.maxAllowed >= 100000 ? 100000 : widget.maxAllowed;
    _amount = initial;
    _controller = TextEditingController(text: initial > 0 ? '$initial' : '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _selectAmount(int val) {
    setState(() {
      _amount = val;
      _controller.text = val.toString();
      _controller.selection = TextSelection.fromPosition(
        TextPosition(offset: _controller.text.length),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final isValid = _amount > 0 && _amount <= widget.maxAllowed;
    final isExceeded = _amount > widget.maxAllowed;

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppDimensions.modalRadius),
        ),
        border: Border(
          top: BorderSide(color: Theme.of(context).colorScheme.outline, width: 1.0),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        AppDimensions.pagePaddingH,
        AppDimensions.space16,
        AppDimensions.pagePaddingH,
        AppDimensions.pagePaddingH + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppDimensions.space16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppDimensions.space8),
                    decoration: BoxDecoration(
                      color: AppColors.statusOrange.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      LucideIcons.trendingDown,
                      color: AppColors.statusOrange,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: AppDimensions.space12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bajar Base a Caja',
                          style: AppTextStyles.titleLarge.copyWith(color: Theme.of(context).colorScheme.onSurface),
                        ),
                        Text(
                          'Disponible para bajar: ${widget.maxAllowed.toCop}',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(LucideIcons.x, color: Theme.of(context).colorScheme.onSurface),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AppDimensions.space16),

              // Chips rápidos ($100k, $200k, $300k, $400k, $500k)
              Text(
                'Montos rápidos',
                style: AppTextStyles.labelMedium.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppDimensions.space8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final q in _quickAmounts)
                    ActionChip(
                      label: Text('\$${q ~/ 1000}k'),
                      avatar: q == _amount
                          ? const Icon(LucideIcons.check, size: 16)
                          : null,
                      backgroundColor: q == _amount
                          ? AppColors.statusOrange.withValues(alpha: 0.15)
                          : Theme.of(context).colorScheme.surfaceContainerLowest,
                      side: BorderSide(
                        color: q == _amount
                            ? AppColors.statusOrange
                            : Theme.of(context).colorScheme.outline,
                        width: q == _amount ? 1.5 : 1,
                      ),
                      labelStyle: TextStyle(
                        fontWeight: q == _amount
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: q == _amount ? AppColors.statusOrange : Theme.of(context).colorScheme.onSurface,
                      ),
                      onPressed: () => _selectAmount(q),
                    ),
                ],
              ),
              const SizedBox(height: AppDimensions.space16),

              // Campo numérico directo
              Text(
                'O escribe el valor exacto:',
                style: AppTextStyles.labelMedium.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppDimensions.space8),
              TextField(
                controller: _controller,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  prefixText: '\$ ',
                  prefixStyle: AppTextStyles.headlineSmall.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  hintText: '0',
                  suffixIcon: _controller.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(LucideIcons.x),
                          onPressed: () {
                            _controller.clear();
                            setState(() => _amount = 0);
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surfaceContainerLowest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                    borderSide: BorderSide(color: Theme.of(context).colorScheme.outline),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                    borderSide: BorderSide(color: Theme.of(context).colorScheme.outline),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                    borderSide: const BorderSide(color: AppColors.statusOrange, width: 1.5),
                  ),
                  errorText: isExceeded
                      ? 'No puedes descargar más de ${widget.maxAllowed.toCop}'
                      : null,
                ),
                style: AppTextStyles.headlineSmall.copyWith(
                  color: AppColors.statusOrange,
                  fontWeight: FontWeight.bold,
                ),
                onChanged: (val) {
                  setState(() {
                    _amount = int.tryParse(val) ?? 0;
                  });
                },
              ),
              const SizedBox(height: AppDimensions.space8),
              if (!isExceeded && isValid)
                Text(
                  'Quedarán en base por descargar: ${(widget.maxAllowed - _amount).toCop}',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              const SizedBox(height: AppDimensions.space20),

              // Botón de confirmación
              SizedBox(
                height: AppDimensions.buttonHeightMd,
                child: FilledButton.icon(
                  onPressed: isValid
                      ? () {
                          HapticFeedback.mediumImpact();
                          Navigator.of(context).pop(_amount);
                        }
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.statusOrange,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                    ),
                  ),
                  icon: const Icon(LucideIcons.circleCheck),
                  label: Text(
                    isValid
                        ? 'Confirmar Descarga (${_amount.toCop})'
                        : 'Ingresa un monto válido',
                    style: AppTextStyles.labelLarge.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppDimensions.space8),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Settle Liquor Debt Bottom Sheet ───────────────────────────────────────────

class _LiquorSettlementResult {
  const _LiquorSettlementResult({
    required this.amount,
    this.note,
  });

  final int amount;
  final String? note;
}

class _SettleLiquorSheet extends StatefulWidget {
  const _SettleLiquorSheet({required this.summary});

  final WalletSummary summary;

  @override
  State<_SettleLiquorSheet> createState() => _SettleLiquorSheetState();
}

class _SettleLiquorSheetState extends State<_SettleLiquorSheet> {
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  int _amount = 0;
  int? _selectedTxId;

  static final _timeFormat = DateFormat('hh:mm a', 'es_CO');

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController();
    _noteController = TextEditingController();

    final liquorTxs = widget.summary.transactions
        .where((t) => t.type == TransactionType.liquorAdjustment)
        .toList();

    if (liquorTxs.length == 1) {
      final first = liquorTxs.first;
      _selectedTxId = first.id;
      final autoAmt = first.amount > widget.summary.totalLiquorDebt
          ? widget.summary.totalLiquorDebt
          : first.amount;
      _amount = autoAmt;
      _amountController.text = autoAmt.toString();
      _noteController.text = 'Pago en caja: ${first.note ?? "Botella"}';
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _selectBottle(BaseTransactionEntity tx) {
    setState(() {
      _selectedTxId = tx.id;
      final targetAmount = tx.amount > widget.summary.totalLiquorDebt
          ? widget.summary.totalLiquorDebt
          : tx.amount;
      _amount = targetAmount;
      _amountController.text = targetAmount.toString();
      _noteController.text = 'Pago en caja: ${tx.note ?? "Botella"}';
    });
  }

  void _setAmount(int val) {
    setState(() {
      _selectedTxId = null;
      _amount = val;
      _amountController.text = val > 0 ? val.toString() : '';
      if (_noteController.text.isEmpty) {
        _noteController.text = 'Abono licor en caja';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final maxAllowed = widget.summary.totalLiquorDebt;
    final isValid = _amount > 0 && _amount <= maxAllowed;
    final isExceeded = _amount > maxAllowed;

    final liquorTxs = widget.summary.transactions
        .where((t) => t.type == TransactionType.liquorAdjustment)
        .toList();

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppDimensions.modalRadius),
        ),
        border: Border(
          top: BorderSide(color: Theme.of(context).colorScheme.outline, width: 1.0),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        AppDimensions.pagePaddingH,
        AppDimensions.space16,
        AppDimensions.pagePaddingH,
        AppDimensions.pagePaddingH + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Handle
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppDimensions.space16),

              // Title Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppDimensions.space8),
                    decoration: BoxDecoration(
                      color: AppColors.statusPurple.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      LucideIcons.wine,
                      color: AppColors.statusPurple,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: AppDimensions.space12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pagar Botella en Caja',
                          style: AppTextStyles.titleLarge.copyWith(color: Theme.of(context).colorScheme.onSurface),
                        ),
                        Text(
                          'Deuda de licor pendiente: ${maxAllowed.toCop}',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(LucideIcons.x, color: Theme.of(context).colorScheme.onSurface),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AppDimensions.space16),

              // Quick pay-all button chip
              Row(
                children: [
                  ActionChip(
                    avatar: const Icon(
                      LucideIcons.zap,
                      size: 16,
                      color: AppColors.statusPurple,
                    ),
                    label: Text('Liquidar Todo (${maxAllowed.toCop})'),
                    backgroundColor: Theme.of(context).colorScheme.surfaceContainerLowest,
                    side: BorderSide(
                      color: AppColors.statusPurple.withValues(alpha: 0.4),
                    ),
                    labelStyle: AppTextStyles.labelMedium.copyWith(
                      color: AppColors.statusPurple,
                      fontWeight: FontWeight.bold,
                    ),
                    onPressed: () => _setAmount(maxAllowed),
                  ),
                ],
              ),
              const SizedBox(height: AppDimensions.space16),

              // List of bottles charged (if any)
              if (liquorTxs.isNotEmpty) ...[
                Text(
                  'Selecciona una botella de la lista:',
                  style: AppTextStyles.labelMedium.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppDimensions.space8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 180),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: liquorTxs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final tx = liquorTxs[index];
                      final isSelected = _selectedTxId == tx.id;
                      final timeStr = _timeFormat.format(tx.timestamp);

                      return InkWell(
                        onTap: () => _selectBottle(tx),
                        borderRadius:
                            BorderRadius.circular(AppDimensions.radiusMd),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppDimensions.space12,
                            vertical: AppDimensions.space10,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppColors.statusPurple.withValues(alpha: 0.12)
                                : Theme.of(context).colorScheme.surfaceContainerLowest,
                            borderRadius:
                                BorderRadius.circular(AppDimensions.radiusMd),
                            border: Border.all(
                              color: isSelected
                                  ? AppColors.statusPurple
                                  : Theme.of(context).colorScheme.outline,
                              width: isSelected ? 2 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isSelected
                                    ? LucideIcons.circleCheck
                                    : LucideIcons.circle,
                                color: isSelected
                                    ? AppColors.statusPurple
                                    : Theme.of(context).colorScheme.onSurfaceVariant,
                                size: 20,
                              ),
                              const SizedBox(width: AppDimensions.space10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tx.note ?? 'Botella de licor',
                                      style: AppTextStyles.titleSmall.copyWith(
                                        color: Theme.of(context).colorScheme.onSurface,
                                        fontWeight: isSelected
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                      ),
                                    ),
                                    Text(
                                      timeStr,
                                      style: AppTextStyles.labelSmall.copyWith(
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                tx.amount.toCop,
                                style: AppTextStyles.receiptTotal.copyWith(
                                  fontSize: 16,
                                  color: AppColors.statusPurple,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: AppDimensions.space16),
              ],

              // Custom amount input
              Text(
                'Monto a pagar en caja (COP)',
                style: AppTextStyles.labelMedium.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppDimensions.space8),
              TextField(
                controller: _amountController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  prefixText: '\$ ',
                  prefixStyle: AppTextStyles.headlineSmall.copyWith(
                    color: AppColors.statusPurple,
                  ),
                  hintText: '0',
                  suffixIcon: _amountController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(LucideIcons.x),
                          onPressed: () {
                            _amountController.clear();
                            setState(() {
                              _amount = 0;
                              _selectedTxId = null;
                            });
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surfaceContainerLowest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                    borderSide: BorderSide(color: Theme.of(context).colorScheme.outline),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                    borderSide: BorderSide(color: Theme.of(context).colorScheme.outline),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                    borderSide: const BorderSide(color: AppColors.statusPurple, width: 1.5),
                  ),
                  errorText: isExceeded
                      ? 'No puedes liquidar más de ${maxAllowed.toCop}'
                      : null,
                ),
                style: AppTextStyles.headlineSmall.copyWith(
                  color: AppColors.statusPurple,
                  fontWeight: FontWeight.bold,
                ),
                onChanged: (val) {
                  setState(() {
                    _amount = int.tryParse(val) ?? 0;
                    _selectedTxId = null;
                  });
                },
              ),
              const SizedBox(height: AppDimensions.space12),

              // Note / concept
              TextField(
                controller: _noteController,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: 'Concepto / Detalle (opcional)',
                  labelStyle: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  hintText: 'Ej. Pago Aguardiente en caja',
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surfaceContainerLowest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                    borderSide: BorderSide(color: Theme.of(context).colorScheme.outline),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                    borderSide: BorderSide(color: Theme.of(context).colorScheme.outline),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                    borderSide: const BorderSide(color: AppColors.statusPurple, width: 1.5),
                  ),
                  prefixIcon: const Icon(LucideIcons.fileText),
                ),
              ),
              const SizedBox(height: AppDimensions.space12),

              // Summary calculation
              if (!isExceeded && isValid)
                Container(
                  padding: const EdgeInsets.all(AppDimensions.space12),
                  decoration: BoxDecoration(
                    color: AppColors.statusPurple.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                    border: Border.all(
                      color: AppColors.statusPurple.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Deuda restante:',
                        style: AppTextStyles.bodyMedium.copyWith(color: Theme.of(context).colorScheme.onSurface),
                      ),
                      Text(
                        (maxAllowed - _amount).toCop,
                        style: AppTextStyles.titleMedium.copyWith(
                          color: AppColors.statusPurple,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: AppDimensions.space20),

              // Confirmation button
              SizedBox(
                height: AppDimensions.buttonHeightMd,
                child: FilledButton.icon(
                  onPressed: isValid
                      ? () {
                          HapticFeedback.mediumImpact();
                          final noteText = _noteController.text.trim();
                          Navigator.of(context).pop(
                            _LiquorSettlementResult(
                              amount: _amount,
                              note: noteText.isEmpty
                                  ? 'Pago de licor en caja'
                                  : noteText,
                            ),
                          );
                        }
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.statusPurple,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                    ),
                  ),
                  icon: const Icon(LucideIcons.banknote),
                  label: Text(
                    isValid
                        ? 'Registrar Pago en Caja (${_amount.toCop})'
                        : 'Ingresa un monto válido',
                    style: AppTextStyles.labelLarge.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppDimensions.space8),
            ],
          ),
        ),
      ),
    );
  }
}


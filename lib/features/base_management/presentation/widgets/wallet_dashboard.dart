import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/wallet_summary.dart';
import 'financial_metric_card.dart';
import 'incremento_button.dart';
import 'transaction_log_tile.dart';
import 'wallet_header.dart';

class WalletActiveDashboard extends StatefulWidget {
  const WalletActiveDashboard({
    super.key,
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
  State<WalletActiveDashboard> createState() => WalletActiveDashboardState();
}

class WalletActiveDashboardState extends State<WalletActiveDashboard> {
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
        WalletHeader(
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
                  WalletNegativeBalanceAlert(onTap: widget.onRequestIncrease),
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
                WalletDecrementoButton(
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
                ? const WalletEmptyTransactions()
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

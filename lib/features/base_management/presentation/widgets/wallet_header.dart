import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/animated_amount.dart';
import '../../../../core/widgets/receipt_widgets.dart';
import '../../domain/entities/wallet_summary.dart';

class WalletHeader extends StatelessWidget {
  const WalletHeader({
    super.key,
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
              WalletSolvencyBadge(isSolvent: summary.isSolvent),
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

class WalletSolvencyBadge extends StatelessWidget {
  const WalletSolvencyBadge({super.key, required this.isSolvent});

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

class WalletEmptyTransactions extends StatelessWidget {
  const WalletEmptyTransactions({super.key});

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

class WalletNegativeBalanceAlert extends StatelessWidget {
  const WalletNegativeBalanceAlert({super.key, required this.onTap});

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

class WalletDecrementoButton extends StatelessWidget {
  const WalletDecrementoButton({
    super.key,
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

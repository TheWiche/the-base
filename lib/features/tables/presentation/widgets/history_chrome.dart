import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../domain/entities/table_session_entity.dart';
import '../screens/table_history_detail_screen.dart';

class HistoryModeToggle extends StatelessWidget {
  const HistoryModeToggle({
    super.key,
    required this.currentMode,
    required this.onModeChanged,
  });

  final HistoryDetailMode currentMode;
  final ValueChanged<HistoryDetailMode> onModeChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E28) : const Color(0xFFE8E8EE),
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          Expanded(
            child: _buildButton(
              title: 'Modo Agrupado',
              icon: LucideIcons.receiptText,
              isSelected: currentMode == HistoryDetailMode.agrupado,
              isDark: isDark,
              onTap: () => onModeChanged(HistoryDetailMode.agrupado),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _buildButton(
              title: 'Modo Cronológico',
              icon: LucideIcons.history,
              isSelected: currentMode == HistoryDetailMode.cronologico,
              isDark: isDark,
              onTap: () => onModeChanged(HistoryDetailMode.cronologico),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildButton({
    required String title,
    required IconData icon,
    required bool isSelected,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    final bg = isSelected ? AppColors.primary : Colors.transparent;
    final fg = isSelected
        ? AppColors.onPrimary
        : (isDark ? AppColors.darkOnSurfaceVariant : AppColors.lightOnSurfaceVariant);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  )
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 6),
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Encabezado de recibo de historial ─────────────────────────────────────────

class HistoryReceiptHeader extends StatelessWidget {
  const HistoryReceiptHeader({
    super.key,
    required this.barName,
    required this.session,
  });

  final String barName;
  final TableSessionEntity session;

  @override
  Widget build(BuildContext context) {
    final openedStr = DateFormat('dd/MM/yyyy · HH:mm', 'es_CO').format(session.openedAt);
    final closedStr =
        session.closedAt != null ? DateFormat('HH:mm', 'es_CO').format(session.closedAt!) : '—';

    return Column(
      children: [
        Text(
          barName.toUpperCase(),
          style:
              AppTextStyles.receiptTitle.copyWith(color: Theme.of(context).colorScheme.onSurface),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),
        Text(
          'MESA ${session.tableNumber}${session.apodo != null ? ' · "${session.apodo}"' : ''}',
          style: AppTextStyles.receiptBodyBold
              .copyWith(color: Theme.of(context).colorScheme.onSurface),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 2),
        Text(
          'Apertura: $openedStr  |  Cierre: $closedStr',
          style: AppTextStyles.receiptSmall
              .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          textAlign: TextAlign.center,
        ),
        if (session.verificationCode != null && session.verificationCode!.isNotEmpty) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.paperLine.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: AppColors.paperLine),
            ),
            child: Text(
              'FACTURA: ${session.verificationCode}',
              style: AppTextStyles.receiptBodyBold.copyWith(
                letterSpacing: 1.2,
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ── Modo Agrupado: Consolidado + Métodos de pago + Factura ─────────────────────

class HistoryEmptyBody extends StatelessWidget {
  const HistoryEmptyBody({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        'Sin información registrada en esta cuenta.',
        style: AppTextStyles.bodyMedium.copyWith(
          color: Theme.of(context).brightness == Brightness.dark
              ? AppColors.darkDisabled
              : AppColors.lightDisabled,
        ),
      ),
    );
  }
}

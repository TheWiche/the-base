import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../domain/entities/payment_receipt_entity.dart';
import 'billing_style.dart';

class BillingBottomBar extends StatelessWidget {
  const BillingBottomBar({
    super.key,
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
                style:
                    billingSheetStyle(13, FontWeight.w700, scheme.onSurfaceVariant, height: 1.5)),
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
                style: billingSheetStyle(12, FontWeight.w700, scheme.onSurfaceVariant),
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
          BillingGreenButton(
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

class BillingGreenButton extends StatelessWidget {
  const BillingGreenButton({
    super.key,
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
                    style: billingSheetStyle(15, FontWeight.w800, Colors.white),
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
class BillingPaymentMethodContent extends StatelessWidget {
  const BillingPaymentMethodContent({
    super.key,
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
            style: billingSheetStyle(18, FontWeight.w700, scheme.onSurface),
          ),
          if (selectedCount == 0 && hasUnpaid)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Se cobrará el saldo pendiente de la mesa sin necesidad de marcar ítem por ítem.',
                style: billingSheetStyle(12.5, FontWeight.w400, scheme.onSurfaceVariant),
              ),
            ),
          const SizedBox(height: 12),
          BillingMethodTile(
            icon: LucideIcons.banknote,
            label: 'EFECTIVO',
            description: 'Calcula el vuelto automáticamente.',
            color: AppColors.statusGreen,
            onTap: () => onPickMethod(PaymentMethod.cash),
          ),
          const SizedBox(height: 12),
          BillingMethodTile(
            icon: LucideIcons.smartphone,
            label: 'TRANSFERENCIA',
            description: 'Foto del comprobante y listo.',
            color: AppColors.statusBlue,
            onTap: () => onPickMethod(PaymentMethod.transfer),
          ),
          const SizedBox(height: 12),
          BillingMethodTile(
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

class BillingMethodTile extends StatelessWidget {
  const BillingMethodTile({
    super.key,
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
                  Text(label, style: billingSheetStyle(15, FontWeight.w900, color)),
                  Text(
                    description,
                    style: billingSheetStyle(
                        12.5, FontWeight.w400, Theme.of(context).colorScheme.onSurfaceVariant),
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

class BillingErrorBody extends StatelessWidget {
  const BillingErrorBody({super.key, required this.error});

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

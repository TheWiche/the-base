import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/pwa_formatters.dart';
import '../../../../core/widgets/photo_viewer_dialog.dart';
import '../../../payments/domain/payment_history.dart';

TextStyle _t(double size, FontWeight w, Color color, {double? height}) => TextStyle(
      fontFamily: 'Nunito',
      fontSize: size,
      fontWeight: w,
      color: color,
      height: height ?? 1.35,
    );

class _ProductLines extends StatelessWidget {
  const _ProductLines({required this.products});

  final List<HistoryProduct> products;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        for (final p in products)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 1),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    '${p.qty}× ${p.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _t(13, FontWeight.w400, scheme.onSurface),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  p.subtotal.toCop,
                  style: _t(13, FontWeight.w400, scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ProofPhoto extends StatelessWidget {
  const _ProofPhoto({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final file = File(path);
    return Align(
      alignment: Alignment.centerLeft,
      child: GestureDetector(
        onTap: () => showPhotoViewerDialog(
          context: context,
          file: file,
          header: Text(
            'Comprobante de transferencia',
            style: _t(15, FontWeight.w800, scheme.onSurface),
          ),
          actions: (_) => const [],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(border: Border.all(color: scheme.outline)),
            child: FileImageOrFallback(file: file, cacheWidth: 160),
          ),
        ),
      ),
    );
  }
}

class _PaymentCard extends StatelessWidget {
  const _PaymentCard({required this.entry});

  final PaymentHistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final payment = entry.payment;
    final cash = payment.isCash;
    final accent = cash ? AppColors.statusGreen : AppColors.statusBlue;
    final photoPath = payment.photoPath;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  cash ? LucideIcons.banknote : LucideIcons.smartphone,
                  size: 17,
                  color: accent,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${cash ? 'Efectivo' : 'Transferencia'}'
                      '${entry.payer != null ? ' · ${entry.payer}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _t(13, FontWeight.w800, scheme.onSurface),
                    ),
                    Text(
                      formatTimeHHmm(payment.paidAt),
                      style: _t(11.5, FontWeight.w400, scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Text(entry.net.toCop, style: _t(17, FontWeight.w900, accent)),
            ],
          ),
          const SizedBox(height: 8),
          if (entry.isAdvance && entry.products.isEmpty)
            Row(
              children: [
                Icon(LucideIcons.wallet, size: 14, color: scheme.onSurfaceVariant),
                const SizedBox(width: 6),
                Text(
                  'Abono sin productos asignados',
                  style: _t(12.5, FontWeight.w600, scheme.onSurfaceVariant),
                ),
              ],
            )
          else
            _ProductLines(products: entry.products),
          if (payment.changeGiven > 0 || payment.tipAmount > 0) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 2,
              children: [
                if (payment.changeGiven > 0)
                  Text(
                    'Recibido ${payment.amountPaid.toCop} · Vuelto ${payment.changeGiven.toCop}',
                    style: _t(12, FontWeight.w600, scheme.onSurfaceVariant),
                  ),
                if (payment.tipAmount > 0)
                  Text(
                    'Propina ${payment.tipAmount.toCop}',
                    style: _t(12, FontWeight.w600, AppColors.statusGreen),
                  ),
              ],
            ),
          ],
          if (photoPath != null && photoPath.isNotEmpty) ...[
            const SizedBox(height: 8),
            _ProofPhoto(path: photoPath),
          ],
        ],
      ),
    );
  }
}

/// Every payment of a table in order, with the products each one covered, plus what
/// is still owed (`PaymentHistoryView` de la PWA).
class PaymentHistoryView extends StatelessWidget {
  const PaymentHistoryView({super.key, required this.history});

  final PaymentHistory history;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final entries = history.entries;
    final pending = history.pending;
    final unassigned = history.unassigned;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (entries.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              'Aún no hay pagos en esta mesa.',
              textAlign: TextAlign.center,
              style: _t(13, FontWeight.w600, scheme.onSurfaceVariant),
            ),
          ),
        for (final entry in entries) ...[
          _PaymentCard(entry: entry),
          const SizedBox(height: 12),
        ],
        if (unassigned.products.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'PAGADO SIN DETALLE',
                  style: _t(11, FontWeight.w900, scheme.onSurface).copyWith(letterSpacing: 0.8),
                ),
                const SizedBox(height: 6),
                _ProductLines(products: unassigned.products),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (pending.products.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'FALTA POR PAGAR',
                      style:
                          _t(11, FontWeight.w900, AppColors.primary).copyWith(letterSpacing: 0.8),
                    ),
                    Text(pending.total.toCop, style: _t(14, FontWeight.w900, AppColors.primary)),
                  ],
                ),
                const SizedBox(height: 6),
                _ProductLines(products: pending.products),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Total pagado', style: _t(14, FontWeight.w900, scheme.onSurface)),
              Text(
                history.totalPaid.toCop,
                style: _t(14, FontWeight.w900, AppColors.statusGreen),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

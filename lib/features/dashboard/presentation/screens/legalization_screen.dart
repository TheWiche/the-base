import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/gallery/gallery_saver.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/pwa_formatters.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/master_ticket_view.dart';
import '../../../../core/widgets/photo_viewer_dialog.dart';
import '../../../../core/widgets/pwa_page_header.dart';
import '../../../../core/widgets/receipt_widgets.dart';
import '../../../payments/domain/entities/payment_receipt_entity.dart';
import '../providers/dashboard_providers.dart';

/// Legalizar transferencias (`LegalizationScreen` de la PWA): el cajero
/// confirma en caja cada transferencia que el mesero capturó.
///
///   • Pendientes: capturadas, aún sin verificar en caja.
///   • Legalizadas: ya confirmadas.
///
/// "COBRADO EN CAJA" llama a [LegalizationNotifier.legalizeTransfer]; el stream
/// de Isar se re-emite y el saldo disponible del mesero se actualiza al instante.
class LegalizationScreen extends ConsumerStatefulWidget {
  const LegalizationScreen({super.key});

  @override
  ConsumerState<LegalizationScreen> createState() => _LegalizationScreenState();
}

class _LegalizationScreenState extends ConsumerState<LegalizationScreen> {
  bool _showPending = true;

  Future<void> _onLegalizar(PaymentReceiptEntity receipt) async {
    HapticFeedback.mediumImpact();
    final failure = await ref
        .read(legalizationProvider.notifier)
        .legalizeTransfer(receipt.id);

    if (!mounted) return;
    if (failure != null) {
      AppToast.error(context, failure.message);
      return;
    }
    AppToast.success(
        context, 'Transferencia de ${receipt.amountPaid.toCop} legalizada.');
  }

  void _zoom(String path) {
    showPhotoViewerDialog(
      context: context,
      file: File(path),
      maxHeightFactor: 0.65,
      actions: (ctx) => [
        SizedBox(
          height: 46,
          child: OutlinedButton.icon(
            onPressed: () async {
              final saved = await GallerySaver.saveImage(
                sourcePath: path,
                fileName: 'comprobante_${DateTime.now().millisecondsSinceEpoch}.jpg',
              );
              if (!mounted) return;
              if (saved != null) {
                AppToast.success(context, 'Foto descargada.');
              } else {
                AppToast.error(context, 'No se pudo guardar la foto.');
              }
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.onSurface,
              side: BorderSide(color: Theme.of(ctx).colorScheme.outline),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(LucideIcons.download, size: 17),
            label: const Text(
              'Descargar foto',
              style: TextStyle(
                  fontFamily: 'Nunito', fontWeight: FontWeight.w700, fontSize: 14),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final pending = ref.watch(pendingTransfersProvider);
    final legalized = ref.watch(legalizedTransfersProvider);
    final list = _showPending ? pending : legalized;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: Column(
        children: [
          PwaPageHeader(
            title: 'Legalizar Transferencias',
            onBack: () => context.canPop() ? context.pop() : context.go('/'),
          ),
          Container(
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              border: Border(bottom: BorderSide(color: scheme.outline)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _TabButton(
                    label: 'Pendientes',
                    count: pending.length,
                    badgeColor: AppColors.statusOrange,
                    selected: _showPending,
                    onTap: () => setState(() => _showPending = true),
                  ),
                ),
                Expanded(
                  child: _TabButton(
                    label: 'Legalizadas',
                    count: legalized.length,
                    badgeColor: AppColors.statusGreen,
                    selected: !_showPending,
                    onTap: () => setState(() => _showPending = false),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? _EmptyTab(pending: _showPending)
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (_, i) => _TransferCard(
                      receipt: list[i],
                      isPending: _showPending,
                      onLegalizar: () => _onLegalizar(list[i]),
                      onZoom: _zoom,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// ── Tabs ─────────────────────────────────────────────────────────────────────

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.count,
    required this.badgeColor,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final Color badgeColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? AppColors.primary
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              width: 2,
              color: selected ? AppColors.primary : Colors.transparent,
            ),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: badgeColor,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Transfer card ────────────────────────────────────────────────────────────

class _TransferCard extends StatelessWidget {
  const _TransferCard({
    required this.receipt,
    required this.isPending,
    required this.onLegalizar,
    required this.onZoom,
  });

  final PaymentReceiptEntity receipt;
  final bool isPending;
  final VoidCallback onLegalizar;
  final void Function(String path) onZoom;

  @override
  Widget build(BuildContext context) {
    final soft = Theme.of(context).colorScheme.onSurfaceVariant;
    final accent = isPending ? AppColors.statusOrange : AppColors.statusGreen;
    final method = receipt.transferMethod;
    final methodColor = method?.displayColor ?? AppColors.statusBlue;
    final photoPath = receipt.photoPath;
    final code = receipt.verificationCode;

    return MasterTicketView(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(method?.displayIcon ?? LucideIcons.smartphone,
                    size: 14, color: methodColor),
                const SizedBox(width: 4),
                Text(
                  (method?.displayLabel ?? 'Transferencia').toUpperCase(),
                  style: TextStyle(
                    fontFamily: 'SpaceMono',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: methodColor,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    receipt.tableSessionId == 0
                        ? 'Cobro Suelto'
                        : 'Mesa ${receipt.tableSessionId}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontFamily: 'SpaceMono', fontSize: 11.5, color: soft),
                  ),
                ),
                Text(
                  isPending ? 'PENDIENTE' : 'LEGALIZADA',
                  style: TextStyle(
                    fontFamily: 'SpaceMono',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ],
            ),
            const DashedDivider(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (photoPath != null) ...[
                  InkWell(
                    onTap: () => onZoom(photoPath),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: Theme.of(context).colorScheme.outline),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: FileImageOrFallback(
                          file: File(photoPath), cacheWidth: 160),
                    ),
                  ),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'MONTO TRANSFERIDO',
                        style: TextStyle(
                            fontFamily: 'SpaceMono', fontSize: 11, color: soft),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          receipt.amountPaid.toCop,
                          style: const TextStyle(
                            fontFamily: 'SpaceMono',
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      if (receipt.tipAmount > 0)
                        Text(
                          'Propina: ${receipt.tipAmount.toCop}',
                          style: const TextStyle(
                            fontFamily: 'SpaceMono',
                            fontSize: 11.5,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          formatDateShort(receipt.paidAt),
                          style: TextStyle(
                              fontFamily: 'SpaceMono',
                              fontSize: 11.5,
                              color: soft),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (code != null) ...[
              const DashedDivider(),
              Row(
                children: [
                  const Icon(LucideIcons.keyRound,
                      size: 15, color: AppColors.primaryDark),
                  const SizedBox(width: 8),
                  Text('Código:',
                      style: TextStyle(
                          fontFamily: 'SpaceMono', fontSize: 13, color: soft)),
                  const SizedBox(width: 8),
                  Text(
                    code,
                    style: const TextStyle(
                      fontFamily: 'SpaceMono',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: code));
                      AppToast.info(context, 'Código $code copiado');
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(LucideIcons.copy, size: 15, color: soft),
                    ),
                  ),
                ],
              ),
            ],
            if (isPending)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: onLegalizar,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.statusGreen,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(LucideIcons.circleCheck, size: 18),
                    label: const Text(
                      'COBRADO EN CAJA',
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Empty state ──────────────────────────────────────────────────────────────

class _EmptyTab extends StatelessWidget {
  const _EmptyTab({required this.pending});

  final bool pending;

  @override
  Widget build(BuildContext context) {
    final color = pending ? AppColors.statusGreen : AppColors.statusBlue;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              pending ? LucideIcons.badgeCheck : LucideIcons.smartphone,
              size: 64,
              color: color.withValues(alpha: 0.35),
            ),
            const SizedBox(height: 12),
            Text(
              pending
                  ? 'Sin transferencias pendientes'
                  : 'Sin transferencias legalizadas',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              pending
                  ? 'Todas las transferencias han sido verificadas en caja.'
                  : 'Legaliza las transferencias pendientes para verlas aquí.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 14,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

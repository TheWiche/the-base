import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/settings/bar_settings_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/master_ticket_view.dart';
import '../../../../core/widgets/receipt_paper.dart';
import '../../../../core/widgets/receipt_widgets.dart';
import '../../../tables/domain/entities/table_session_entity.dart';
import '../../domain/entities/order_item_entity.dart';
import '../providers/order_providers.dart';
import 'receipt_view.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

/// Hoja modal de "Factura": tiquete con toggle Cronológica / Agrupada y opción
/// de compartir como imagen o texto.
class FacturaSheet extends ConsumerStatefulWidget {
  const FacturaSheet({super.key, required this.sessionId});

  final int sessionId;

  static Future<void> show(BuildContext context, int sessionId) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FacturaSheet(sessionId: sessionId),
    );
  }

  @override
  ConsumerState<FacturaSheet> createState() => _FacturaSheetState();
}

class _FacturaSheetState extends ConsumerState<FacturaSheet> {
  final _boundaryKey = GlobalKey();
  bool _sharing = false;

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(tableOrderProvider(widget.sessionId)).valueOrNull ?? [];
    final session = ref.watch(tableSessionByIdProvider(widget.sessionId));
    final barName = ref.watch(barNameProvider);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      maxChildSize: 0.96,
      minChildSize: 0.5,
      builder: (context, scrollCtrl) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppDimensions.modalRadius),
          ),
          border: Border.all(color: Theme.of(context).colorScheme.outline),
        ),
        child: Column(
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // ── Tiquete (formato agrupado, listo para compartir) ──
            Expanded(
              child: SingleChildScrollView(
                controller: scrollCtrl,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: RepaintBoundary(
                  key: _boundaryKey,
                  child: MasterTicketView(
                    child: session == null
                        ? const SizedBox.shrink()
                        : _ReceiptContent(
                            barName: barName,
                            session: session,
                            items: items,
                            grouped: true,
                          ),
                  ),
                ),
              ),
            ),
            // ── Compartir ──
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: SizedBox(
                  width: double.infinity,
                  height: AppDimensions.buttonHeightMd,
                  child: FilledButton.icon(
                    onPressed: _sharing || session == null
                        ? null
                        : () => _showShareOptions(session, items, barName),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(AppDimensions.buttonRadius),
                      ),
                    ),
                    icon: const Icon(LucideIcons.share2, size: 20),
                    label: Text(
                      _sharing ? 'Compartiendo…' : 'Compartir factura',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Colors.white,
                      ),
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

  void _showShareOptions(
    TableSessionEntity session,
    List<OrderItemEntity> items,
    String barName,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: Theme.of(ctx).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppDimensions.modalRadius),
          ),
          border: Border.all(color: Theme.of(ctx).colorScheme.outline),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              ListTile(
                leading:
                    const Icon(LucideIcons.image, color: AppColors.primary),
                title: Text(
                  'Imagen',
                  style: AppTextStyles.titleMedium.copyWith(color: Theme.of(context).colorScheme.onSurface),
                ),
                subtitle: Text(
                  'Comparte el tiquete como foto',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _shareAsImage();
                },
              ),
              ListTile(
                leading:
                    const Icon(LucideIcons.fileText, color: AppColors.primary),
                title: Text(
                  'Texto',
                  style: AppTextStyles.titleMedium.copyWith(color: Theme.of(context).colorScheme.onSurface),
                ),
                subtitle: Text(
                  'Comparte el tiquete como texto',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _shareAsText(session, items, barName);
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _shareAsImage() async {
    setState(() => _sharing = true);
    try {
      final boundary = _boundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return;
      final dir = await getTemporaryDirectory();
      final file = await File('${dir.path}/factura_${DateTime.now().millisecondsSinceEpoch}.png')
          .writeAsBytes(bytes.buffer.asUint8List());
      await Share.shareXFiles([XFile(file.path)]);
    } catch (_) {
      if (mounted) {
        AppToast.error(context, 'No se pudo generar la imagen.');
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _shareAsText(
    TableSessionEntity session,
    List<OrderItemEntity> items,
    String barName,
  ) async {
    final text = buildReceiptText(
      barName: barName,
      tableNumber: session.tableNumber,
      // Sin apodo: la factura es para el cliente.
      apodo: null,
      openedAt: session.openedAt,
      items: items,
      grouped: true,
    );
    await Share.share(text, subject: 'Factura Mesa ${session.tableNumber}');
  }
}

// dart:io File via conditional-free import.
// (path_provider ya trae dart:io a través de la plataforma.)

class _ReceiptContent extends StatelessWidget {
  const _ReceiptContent({
    required this.barName,
    required this.session,
    required this.items,
    required this.grouped,
  });

  final String barName;
  final TableSessionEntity session;
  final List<OrderItemEntity> items;
  final bool grouped;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReceiptHeader(
          barName: barName,
          tableNumber: session.tableNumber,
          // Sin apodo: es interno del mesero; la factura es para el cliente.
          apodo: null,
          openedAt: session.openedAt,
        ),
        const DashedDivider(padding: EdgeInsets.symmetric(vertical: 10)),
        if (grouped)
          ReceiptGrouped(items: items)
        else
          ReceiptChronological(items: items),
        const DashedDivider(padding: EdgeInsets.symmetric(vertical: 10)),
        ReceiptFooter(items: items, showThanks: true),
      ],
    );
  }
}


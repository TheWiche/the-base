import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import 'package:share_plus/share_plus.dart';

import '../../../../core/gallery/gallery_saver.dart';
import '../../../../core/gallery/transfer_photos.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/pwa_formatters.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/photo_viewer_dialog.dart';
import '../../../../core/widgets/pwa_page_header.dart';

/// Fotos guardadas en Bonanza_Transferencias, más recientes primero.
final transferPhotosProvider = FutureProvider.autoDispose<List<File>>(
  (ref) => listTransferPhotos(),
);

/// Comprobantes (`ComprobantesScreen` de la PWA): fotos de transferencias y
/// capturas sueltas. Tocar una foto la abre para compartir, descargar o borrar.
class ComprobantesScreen extends ConsumerWidget {
  const ComprobantesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photosAsync = ref.watch(transferPhotosProvider);

    return Scaffold(
      body: Column(
        children: [
          PwaPageHeader(
            title: 'Comprobantes',
            onBack: () => context.canPop() ? context.pop() : context.go('/'),
          ),
          Expanded(
            child: photosAsync.when(
              loading: () => const Center(
                child: SizedBox(
                  width: 32,
                  height: 32,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: AppColors.primary,
                  ),
                ),
              ),
              error: (_, __) => const _Empty(),
              data: (files) {
                if (files.isEmpty) return const _Empty();
                return GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.8,
                  ),
                  itemCount: files.length,
                  itemBuilder: (_, i) => _PhotoTile(
                    file: files[i],
                    onTap: () => _open(context, ref, files[i]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _open(BuildContext context, WidgetRef ref, File file) {
    final date = file.statSync().modified;
    showPhotoViewerDialog(
      context: context,
      file: file,
      header: Text(
        formatDateShort(date),
        style: TextStyle(
          fontFamily: 'Nunito',
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      actions: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        final outline = BorderSide(color: scheme.outline);
        final shape =
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
        const label = TextStyle(
            fontFamily: 'Nunito', fontWeight: FontWeight.w700, fontSize: 13);
        return [
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: FilledButton.icon(
                    onPressed: () =>
                        Share.shareXFiles([XFile(file.path)], text: 'Comprobante The Base'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: shape,
                    ),
                    icon: const Icon(LucideIcons.share2, size: 16),
                    label: const Text('Compartir', style: label),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final saved = await GallerySaver.saveImage(
                        sourcePath: file.path,
                        fileName:
                            'comprobante_${DateTime.now().millisecondsSinceEpoch}.jpg',
                      );
                      if (!context.mounted) return;
                      if (saved != null) {
                        AppToast.success(context, 'Imagen guardada en la galería.');
                      } else {
                        AppToast.error(context, 'No se pudo guardar la imagen.');
                      }
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: scheme.onSurface,
                      side: outline,
                      shape: shape,
                    ),
                    icon: const Icon(LucideIcons.download, size: 16),
                    label: const Text('Descargar', style: label),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 44,
                child: OutlinedButton(
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    try {
                      await file.delete();
                    } on FileSystemException {
                      if (context.mounted) {
                        AppToast.error(context, 'No se pudo eliminar la foto.');
                      }
                      return;
                    }
                    ref.invalidate(transferPhotosProvider);
                    if (context.mounted) {
                      AppToast.success(context, 'Foto eliminada.');
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.statusRed,
                    side: outline,
                    shape: shape,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const Tooltip(
                    message: 'Eliminar foto',
                    child: Icon(LucideIcons.trash2, size: 16),
                  ),
                ),
              ),
            ],
          ),
        ];
      },
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.file, required this.onTap});

  final File file;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final date = file.statSync().modified;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            FileImageOrFallback(file: file, cacheWidth: 480),
            Positioned(
              top: 6,
              left: 6,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Icon(LucideIcons.receiptText,
                    size: 14, color: AppColors.primary),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.78),
                    ],
                  ),
                ),
                child: Text(
                  formatDateCompact(date),
                  style: const TextStyle(
                    fontFamily: 'SpaceMono',
                    fontSize: 11,
                    color: Colors.white,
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

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.image,
                size: 64, color: AppColors.primary.withValues(alpha: 0.4)),
            const SizedBox(height: 12),
            Text(
              'Sin comprobantes',
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Las fotos de transferencias y capturas sueltas aparecerán aquí.',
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

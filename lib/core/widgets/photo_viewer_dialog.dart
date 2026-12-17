import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../theme/app_colors.dart';
import 'pwa_dialog.dart';

/// Imagen de un archivo con respaldo si no se puede leer.
class FileImageOrFallback extends StatelessWidget {
  const FileImageOrFallback({
    super.key,
    required this.file,
    this.fit = BoxFit.cover,
    this.cacheWidth,
  });

  final File file;
  final BoxFit fit;
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    return Image.file(
      file,
      fit: fit,
      cacheWidth: cacheWidth,
      errorBuilder: (_, __, ___) => Container(
        color: Colors.black26,
        alignment: Alignment.center,
        child: const Icon(LucideIcons.imageOff, color: AppColors.darkDisabled),
      ),
    );
  }
}

/// Visor de foto del diálogo de la PWA: [header] y botón de cierre arriba, la
/// imagen en negro con esquinas redondas y [actions] debajo.
Future<void> showPhotoViewerDialog({
  required BuildContext context,
  required File file,
  Widget? header,
  required List<Widget> Function(BuildContext dialogContext) actions,
  double maxHeightFactor = 0.6,
}) {
  return showPwaDialog<void>(
    context: context,
    builder: (ctx) {
      final scheme = Theme.of(ctx).colorScheme;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: header ?? const SizedBox.shrink()),
              InkWell(
                onTap: () => Navigator.of(ctx).pop(),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(LucideIcons.x, size: 20, color: scheme.onSurface),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * maxHeightFactor,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ColoredBox(
                color: Colors.black,
                child: InteractiveViewer(
                  child: FileImageOrFallback(file: file, fit: BoxFit.contain),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          ...actions(ctx),
        ],
      );
    },
  );
}

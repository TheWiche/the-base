import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/pwa_dialog.dart';

/// A forgotten order can still be noted down after the bar ran out of the product.
/// True when the waiter wants to note it anyway.
Future<bool> askSoldOut(BuildContext context, String product) async {
  final add = await showPwaDialog<bool>(
    context: context,
    builder: (ctx) {
      final scheme = Theme.of(ctx).colorScheme;
      final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Se acabó: $product',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'La barra avisó que no hay más. Si ya lo habías servido, puedes anotarlo.',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 13.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: shape,
            ),
            child: const Text(
              'Elegir otra cosa',
              style: TextStyle(fontFamily: 'Nunito', fontSize: 14, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
              foregroundColor: scheme.onSurface,
              side: BorderSide(color: scheme.outline),
              shape: shape,
            ),
            child: const Text(
              'Ya lo serví, anotarlo',
              style: TextStyle(fontFamily: 'Nunito', fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      );
    },
  );
  return add ?? false;
}

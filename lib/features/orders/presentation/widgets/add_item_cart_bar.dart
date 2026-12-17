import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../products/domain/entities/product_entity.dart';
import 'add_item_style.dart';

class AddItemCartBar extends StatelessWidget {
  const AddItemCartBar({
    super.key,
    required this.count,
    required this.total,
    required this.onOpen,
  });

  final int count;
  final int total;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.of(context).viewPadding.bottom),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(top: BorderSide(color: scheme.outline)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(LucideIcons.shoppingBag, size: 20, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count producto${count == 1 ? '' : 's'}',
                  style:
                      addItemSheetText(12, FontWeight.w600, scheme.onSurfaceVariant, height: 1.33),
                ),
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Total: '),
                      TextSpan(
                        text: total.toCop,
                        style: const TextStyle(color: AppColors.secondaryDark),
                      ),
                    ],
                  ),
                  style: addItemSheetText(14, FontWeight.w800, scheme.onSurface,
                      height: 1.45, tabular: true),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Opacity(
            opacity: onOpen == null ? 0.4 : 1,
            child: Material(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                onTap: onOpen,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  alignment: Alignment.center,
                  child: Text(
                    'Ver pedido ($count)',
                    style: addItemSheetText(14, FontWeight.w800, Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Banner modificador rápido al pie ──────────────────────────────────────────

class AddItemQuickNotesBanner extends StatelessWidget {
  const AddItemQuickNotesBanner({
    super.key,
    required this.product,
    required this.onNoteTap,
    required this.onClose,
  });

  final ProductEntity product;
  final void Function(String note) onNoteTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.1),
        border: Border.symmetric(
          horizontal: BorderSide(
            color: AppColors.primary.withValues(alpha: 0.35),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Modificar ${product.name}:',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: addItemSheetText(12, FontWeight.w800, AppColors.primary, height: 1.33),
                ),
              ),
              InkWell(
                onTap: onClose,
                child: const Icon(LucideIcons.x, size: 16, color: AppColors.primary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final note in product.defaultNotes)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      onTap: () => onNoteTap(note),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: scheme.surface,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(note,
                            style: addItemSheetText(11, FontWeight.w700, AppColors.primary,
                                height: 1.45)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

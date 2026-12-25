import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../bar_link/domain/sold_out.dart';
import '../../../products/domain/entities/product_entity.dart';
import 'add_item_style.dart';
import 'add_item_sub_sheets.dart';

class AddItemProductGrid extends StatelessWidget {
  const AddItemProductGrid({
    super.key,
    required this.shown,
    required this.cart,
    required this.searching,
    required this.searchQuery,
    required this.hasUniformPrice,
    required this.onPick,
    required this.onQuickNote,
    this.soldOut = const [],
  });

  final List<ProductEntity> shown;
  final List<CartEntry> cart;
  final bool searching;
  final String searchQuery;
  final bool hasUniformPrice;

  /// Products the bar no longer has.
  final List<String> soldOut;
  final void Function(ProductEntity) onPick;
  final void Function(ProductEntity) onQuickNote;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (shown.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          searching ? 'Nada coincide con "$searchQuery".' : 'Sin productos disponibles aquí.',
          textAlign: TextAlign.center,
          style: addItemSheetText(14, FontWeight.w400, scheme.onSurfaceVariant),
        ),
      );
    }

    Widget card(ProductEntity p) {
      final inCart = cart
          .where((e) => e.name == p.name || e.name.startsWith('${p.name} ·'))
          .fold<int>(0, (s, e) => s + e.quantity);
      return AddItemProductCard(
        product: p,
        inCartQty: inCart,
        showPrice: !hasUniformPrice,
        soldOut: isSoldOut(p.name, soldOut),
        onPick: () => onPick(p),
        onQuickNote: () => onQuickNote(p),
      );
    }

    return Column(
      children: [
        for (var i = 0; i < shown.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: card(shown[i])),
                const SizedBox(width: 10),
                Expanded(
                  child: i + 1 < shown.length ? card(shown[i + 1]) : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class AddItemProductCard extends StatelessWidget {
  const AddItemProductCard({
    super.key,
    required this.product,
    required this.inCartQty,
    required this.showPrice,
    required this.onPick,
    required this.onQuickNote,
    this.soldOut = false,
  });

  final ProductEntity product;
  final int inCartQty;
  final bool showPrice;
  final bool soldOut;
  final VoidCallback onPick;
  final VoidCallback onQuickNote;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final inCart = inCartQty > 0;
    final composable = product.isComposable;

    final card = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: addItemCardColor(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: inCart ? AppColors.primary : scheme.outline,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: InkWell(
              onTap: onPick,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          product.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: addItemSheetText(14, FontWeight.w700, scheme.onSurface,
                              height: 1.375),
                        ),
                      ),
                      if (inCart) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text('$inCartQty',
                              style:
                                  addItemSheetText(10, FontWeight.w900, Colors.white, height: 1.5)),
                        ),
                      ],
                    ],
                  ),
                  if (soldOut)
                    Text(
                      'Se acabó',
                      style:
                          addItemSheetText(12, FontWeight.w900, AppColors.statusRed, height: 1.4),
                    ),
                  if (showPrice) ...[
                    const SizedBox(height: 4),
                    Text(
                      product.price.toCop,
                      style: addItemSheetText(
                        13,
                        FontWeight.w800,
                        product.isLiquor ? AppColors.statusPurple : AppColors.secondaryDark,
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (!composable)
                Tooltip(
                  message: 'Notas / cantidad',
                  child: InkWell(
                    onTap: onQuickNote,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.slidersHorizontal,
                              size: 12, color: scheme.onSurfaceVariant),
                          const SizedBox(width: 4),
                          Text('Nota',
                              style: addItemSheetText(11, FontWeight.w700, scheme.onSurfaceVariant,
                                  height: 1.45)),
                        ],
                      ),
                    ),
                  ),
                )
              else
                Text('Elegir base',
                    style: addItemSheetText(11, FontWeight.w700, AppColors.primary)),
              Semantics(
                label: 'Agregar ${product.name}',
                button: true,
                child: Material(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: onPick,
                    borderRadius: BorderRadius.circular(12),
                    child: const SizedBox(
                      width: 32,
                      height: 32,
                      child: Icon(LucideIcons.plus, size: 16, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    return soldOut ? Opacity(opacity: 0.6, child: card) : card;
  }
}

// ── "¿Algo fuera del menú?" ───────────────────────────────────────────────────

class AddItemOutOfMenuCard extends StatelessWidget {
  const AddItemOutOfMenuCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      foregroundPainter: const AddItemDashedRRectPainter(
        color: AppColors.primary,
        radius: 16,
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(LucideIcons.sparkles, size: 20, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('¿Algo fuera del menú?',
                        style:
                            addItemSheetText(14, FontWeight.w800, AppColors.primary, height: 1.45)),
                    Text(
                      'Agrega un producto personalizado o desde acceso rápido',
                      style: addItemSheetText(12, FontWeight.w400, scheme.onSurfaceVariant,
                          height: 1.33),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              const Icon(LucideIcons.plus, size: 18, color: AppColors.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class AddItemDashedRRectPainter extends CustomPainter {
  const AddItemDashedRRectPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        (Offset.zero & size).deflate(0.5),
        Radius.circular(radius),
      ));
    const dash = 4.0, gap = 3.0;
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + dash), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(AddItemDashedRRectPainter old) => old.color != color || old.radius != radius;
}

// ── Barra inferior del pedido ─────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/settings/category_icon_provider.dart';
import '../../../../core/theme/app_colors.dart';
import 'add_item_style.dart';

class AddItemCategoryStrip extends StatelessWidget {
  const AddItemCategoryStrip({
    super.key,
    required this.controller,
    required this.categories,
    required this.selected,
    required this.searching,
    required this.catCounts,
    required this.cartByCat,
    required this.icons,
    required this.chipKeys,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onSelect,
  });

  final bool expanded;
  final VoidCallback onToggleExpanded;
  final ScrollController controller;
  final List<String> categories;
  final String? selected;
  final bool searching;
  final Map<String, int> catCounts;
  final Map<String, int> cartByCat;
  final Map<String, String> icons;
  final Map<String, GlobalKey> chipKeys;
  final void Function(String) onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final toggle = _toggleButton(scheme);

    if (expanded) {
      // Todas las categorías a la vista (con tope de altura y scroll vertical).
      return ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 224),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in categories) _chip(context, scheme, c),
                toggle,
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => LinearGradient(
              colors: const [
                Colors.transparent,
                Colors.black,
                Colors.black,
                Colors.transparent,
              ],
              stops: [
                0,
                14 / rect.width,
                1 - 28 / rect.width,
                1,
              ],
            ).createShader(rect),
            child: SingleChildScrollView(
              controller: controller,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 10),
              physics: const ClampingScrollPhysics(),
              child: Row(
                children: [
                  for (var i = 0; i < categories.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    _chip(context, scheme, categories[i]),
                  ],
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 20, bottom: 10),
          child: toggle,
        ),
      ],
    );
  }

  /// Botón redondo que alterna carrusel ↔ todas las categorías.
  Widget _toggleButton(ColorScheme scheme) {
    final fg = expanded ? const Color(0xFF241A05) : scheme.onSurface;
    return Tooltip(
      message: expanded ? 'Ver como carrusel' : 'Ver todas las categorías',
      child: GestureDetector(
        onTap: onToggleExpanded,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: expanded ? AppColors.primary : scheme.surfaceContainerLow,
            border: Border.all(
              color: expanded ? AppColors.primary : scheme.outline,
            ),
          ),
          child: Icon(
            expanded ? LucideIcons.galleryHorizontal : LucideIcons.layoutGrid,
            size: 16,
            color: fg,
          ),
        ),
      ),
    );
  }

  Widget _chip(BuildContext context, ColorScheme scheme, String cat) {
    final isSel = !searching && cat == selected;
    final fg = isSel ? const Color(0xFF241A05) : scheme.onSurface;
    final inCart = cartByCat[cat] ?? 0;
    final key = chipKeys.putIfAbsent(cat, GlobalKey.new);
    return Opacity(
      opacity: searching ? 0.55 : 1,
      child: GestureDetector(
        key: key,
        onTap: () => onSelect(cat),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          height: 38,
          padding: const EdgeInsets.only(left: 12, right: 10),
          decoration: BoxDecoration(
            color: isSel ? AppColors.primary : scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isSel ? AppColors.primary : scheme.outline,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(categoryIconFor(icons, cat), size: 15, color: fg),
              const SizedBox(width: 6),
              Text(cat, style: addItemSheetText(13, FontWeight.w700, fg)),
              const SizedBox(width: 6),
              Text(
                '${catCounts[cat] ?? 0}',
                style: addItemSheetText(
                  11,
                  FontWeight.w800,
                  fg.withValues(alpha: isSel ? 0.7 : 0.55),
                  tabular: true,
                ),
              ),
              if (inCart > 0) ...[
                const SizedBox(width: 6),
                Container(
                  constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSel ? const Color(0xFF241A05) : AppColors.primary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$inCart',
                    style: addItemSheetText(
                      10,
                      FontWeight.w900,
                      isSel ? AppColors.primary : Colors.white,
                      tabular: true,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── Barra de filtro ───────────────────────────────────────────────────────────

class AddItemFilterBar extends StatelessWidget {
  const AddItemFilterBar({
    super.key,
    required this.searching,
    required this.searchQuery,
    required this.selectedMenuCat,
    required this.subcats,
    required this.selectedSubcat,
    required this.categoryTotal,
    required this.subCounts,
    required this.uniformPrice,
    required this.shownCount,
    required this.onSelectSub,
  });

  final bool searching;
  final String searchQuery;
  final String? selectedMenuCat;
  final List<String> subcats;
  final String? selectedSubcat;
  final int categoryTotal;
  final Map<String, int> subCounts;
  final int? uniformPrice;
  final int shownCount;
  final void Function(String?) onSelectSub;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget left;
    if (searching) {
      left = Text(
        'Buscando “${searchQuery.trim()}” en todo el menú',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: addItemSheetText(13, FontWeight.w800, scheme.onSurface),
      );
    } else if (subcats.isNotEmpty) {
      left = SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final sub in <String?>[null, ...subcats]) ...[
              if (sub != null) const SizedBox(width: 6),
              _subChip(scheme, sub),
            ],
          ],
        ),
      );
    } else {
      left = Text.rich(
        TextSpan(
          children: [
            TextSpan(text: selectedMenuCat ?? ''),
            if (uniformPrice != null)
              TextSpan(
                text: '  ${uniformPrice!.toCop} c/u',
                style: addItemSheetText(12, FontWeight.w700, AppColors.secondaryDark),
              ),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: addItemSheetText(15, FontWeight.w800, scheme.onSurface),
      );
    }

    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.symmetric(
          horizontal: BorderSide(color: scheme.outline),
        ),
      ),
      child: Row(
        children: [
          Expanded(child: Align(alignment: Alignment.centerLeft, child: left)),
          const SizedBox(width: 12),
          Text(
            '$shownCount producto${shownCount == 1 ? '' : 's'}',
            style: addItemSheetText(12, FontWeight.w600, scheme.onSurfaceVariant, tabular: true),
          ),
        ],
      ),
    );
  }

  Widget _subChip(ColorScheme scheme, String? sub) {
    final active = selectedSubcat == sub;
    final n = sub == null ? categoryTotal : (subCounts[sub] ?? 0);
    final color = active ? AppColors.primary : scheme.onSurfaceVariant;
    return GestureDetector(
      onTap: () => onSelectSub(sub),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? AppColors.primary.withValues(alpha: 0.16) : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? AppColors.primary : scheme.outline,
          ),
        ),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '${sub ?? 'Todas'} '),
              TextSpan(
                text: '$n',
                style: TextStyle(color: color.withValues(alpha: 0.6)),
              ),
            ],
          ),
          style: addItemSheetText(12, FontWeight.w700, color),
        ),
      ),
    );
  }
}

// ── Grilla de productos ───────────────────────────────────────────────────────

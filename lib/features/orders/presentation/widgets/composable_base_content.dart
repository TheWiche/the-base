import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../bar_link/domain/sold_out.dart';
import '../../../products/domain/entities/product_entity.dart';
import 'add_item_sub_sheets.dart';
import 'sub_sheet_parts.dart';

class ComposableBaseContent extends StatefulWidget {
  const ComposableBaseContent({
    super.key,
    required this.product,
    required this.available,
    required this.onPick,
    this.soldOut = const [],
  });

  final ProductEntity product;

  /// Productos disponibles del menú (de aquí salen las bases).
  final List<ProductEntity> available;

  /// Lo que la barra avisó que se acabó.
  final List<String> soldOut;

  /// Se llama con la base elegida, su categoría y el modificador (si hay). Con `false`
  /// (por ejemplo, se acabó y el mesero prefiere otra) la hoja sigue abierta.
  final Future<bool> Function(ProductEntity base, String baseCategory, String? note) onPick;

  @override
  State<ComposableBaseContent> createState() => _ComposableBaseContentState();
}

class SheetBaseGrid extends StatelessWidget {
  const SheetBaseGrid({
    super.key,
    required this.options,
    required this.onPick,
    this.soldOut = const [],
  });

  final List<ProductEntity> options;
  final List<String> soldOut;
  final void Function(ProductEntity) onPick;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget cell(ProductEntity opt) {
      final out = isSoldOut(opt.name, soldOut);
      return Opacity(
        opacity: out ? 0.6 : 1,
        child: InkWell(
          onTap: () => onPick(opt),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: sheetCard(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.outline),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        baseLabel(opt.name),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: sheetT(13.5, FontWeight.w700, scheme.onSurface, height: 1.3),
                      ),
                      if (out)
                        Text(
                          'Se acabó',
                          style: sheetT(11, FontWeight.w900, AppColors.statusRed, height: 1.3),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(LucideIcons.plus, size: 16, color: AppColors.primary),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        for (var i = 0; i < options.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: cell(options[i])),
              const SizedBox(width: 10),
              Expanded(
                child: i + 1 < options.length ? cell(options[i + 1]) : const SizedBox.shrink(),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

// ── Cantidad y notas rápidas ──────────────────────────────────────────────────

class _ComposableBaseContentState extends State<ComposableBaseContent> {
  String? _note;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = widget.product;

    IconData groupIcon(String title) => title == 'CERVEZA'
        ? LucideIcons.beer
        : title == 'SODA'
            ? LucideIcons.cupSoda
            : LucideIcons.glassWater;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(LucideIcons.beer, size: 22, color: AppColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name, style: sheetT(18, FontWeight.w700, scheme.onSurface, height: 1.4)),
                    Text('Elige la base · ${p.price.toCop}',
                        style: sheetT(13, FontWeight.w700, AppColors.primary, height: 1.4)),
                  ],
                ),
              ),
              const SheetCloseButton(),
            ],
          ),
          if (p.defaultNotes.isNotEmpty) ...[
            const SizedBox(height: 16),
            const SheetSectionLabel('MODIFICADOR / ESCARCHADO (OPCIONAL)'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final n in p.defaultNotes)
                  SheetNoteChip(
                    label: n,
                    selected: _note == n,
                    onTap: () => setState(() => _note = _note == n ? null : n),
                  ),
              ],
            ),
          ],
          for (final baseCat in p.baseCategories) ...[
            const SizedBox(height: 16),
            SheetSectionLabel(baseGroupTitle(baseCat), icon: groupIcon(baseGroupTitle(baseCat))),
            const SizedBox(height: 8),
            SheetBaseGrid(
              options: widget.available.where((x) => x.category == baseCat).toList(),
              soldOut: widget.soldOut,
              onPick: (opt) async {
                final navigator = Navigator.of(context);
                if (await widget.onPick(opt, baseCat, _note)) navigator.pop();
              },
            ),
          ],
        ],
      ),
    );
  }
}

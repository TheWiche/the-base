import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/pwa_text_field.dart';
import '../../../catalog/domain/entities/catalog_product.dart';
import '../../../catalog/presentation/providers/catalog_providers.dart';
import '../../domain/entities/order_item_entity.dart';
import 'sub_sheet_parts.dart';

class CustomItemContent extends ConsumerStatefulWidget {
  const CustomItemContent({
    super.key,
    required this.onAdd,
    required this.onPickCatalog,
  });

  final void Function(String name, int price, int qty, String? note, bool isLiquor) onAdd;
  final void Function(CatalogProduct) onPickCatalog;

  @override
  ConsumerState<CustomItemContent> createState() => _CustomItemContentState();
}

class _CustomItemContentState extends ConsumerState<CustomItemContent> {
  final _name = TextEditingController();
  final _price = TextEditingController();
  final _note = TextEditingController();
  int _qty = 1;
  bool _isLiquor = false;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _note.dispose();
    super.dispose();
  }

  int get _parsedPrice => int.tryParse(_price.text.trim()) ?? 0;

  Future<void> _saveToCatalog() async {
    final name = _name.text.trim();
    if (name.isEmpty || _parsedPrice <= 0) {
      AppToast.error(context, 'Ingresa nombre y precio válidos.');
      return;
    }
    await ref.read(catalogProvider.notifier).save(CatalogProduct(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          name: name,
          price: _parsedPrice,
          category: _isLiquor ? ProductCategory.liquor : ProductCategory.standard,
        ));
    if (mounted) AppToast.success(context, '"$name" guardado en acceso rápido.');
  }

  void _add() {
    final name = _name.text.trim();
    if (name.isEmpty || _parsedPrice <= 0) {
      AppToast.error(context, 'Nombre y precio válidos son obligatorios.');
      return;
    }
    final note = _note.text.trim();
    widget.onAdd(name, _parsedPrice, _qty, note.isEmpty ? null : note, _isLiquor);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final catalog = ref.watch(catalogProvider).valueOrNull ?? [];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Fuera del menú',
                    style: sheetT(18, FontWeight.w700, scheme.onSurface, height: 1.4)),
              ),
              const SheetCloseButton(padding: 4),
            ],
          ),
          if (catalog.isNotEmpty) ...[
            const SizedBox(height: 12),
            const SheetSectionLabel('ACCESO RÁPIDO'),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final p in catalog)
                  SheetNoteChip(
                    label: '${p.name} · ${p.price.toCop}',
                    selected: false,
                    onTap: () {
                      widget.onPickCatalog(p);
                      Navigator.of(context).pop();
                    },
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          PwaTextField(
            controller: _name,
            hint: 'Nombre del producto',
            textCapitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: PwaTextField(
                  controller: _price,
                  hint: 'Precio',
                  prefix: '\$',
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
              ),
              const SizedBox(width: 8),
              SheetQtyStepper(qty: _qty, onChanged: (v) => setState(() => _qty = v)),
            ],
          ),
          const SizedBox(height: 12),
          PwaTextField(controller: _note, hint: 'Nota (opcional)'),
          const SizedBox(height: 12),
          InkWell(
            onTap: () => setState(() => _isLiquor = !_isLiquor),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Es licor (botella)',
                        style: sheetT(14, FontWeight.w700, scheme.onSurface)),
                  ),
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: Checkbox(
                      value: _isLiquor,
                      onChanged: (v) => setState(() => _isLiquor = v ?? false),
                      activeColor: AppColors.statusPurple,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: _saveToCatalog,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    height: 48,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: scheme.outline),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(LucideIcons.bookmarkPlus, size: 16, color: AppColors.primary),
                        const SizedBox(width: 6),
                        Text('Guardar', style: sheetT(13, FontWeight.w700, AppColors.primary)),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: SheetPrimaryButton(
                  icon: LucideIcons.plus,
                  label: 'Agregar',
                  fontSize: 14,
                  height: 48,
                  onTap: _add,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

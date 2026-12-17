import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/errors/result.dart';
import '../../../../core/settings/category_order_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/pwa_pill.dart';
import '../../../../core/widgets/pwa_prompts.dart';
import '../../../../core/widgets/pwa_text_field.dart';
import '../../domain/entities/product_entity.dart';
import '../providers/product_providers.dart';

/// Editor de producto (`ProductEditorSheet` de la PWA): crear, editar y eliminar.
/// Se muestra dentro de `showPwaSheet` y se cierra solo al guardar o eliminar.
class ProductEditorSheet extends ConsumerStatefulWidget {
  const ProductEditorSheet({super.key, required this.existing, required this.allProducts});

  /// `null` = producto nuevo.
  final ProductEntity? existing;
  final List<ProductEntity> allProducts;

  @override
  ConsumerState<ProductEditorSheet> createState() => _ProductEditorSheetState();
}

class _ProductEditorSheetState extends ConsumerState<ProductEditorSheet> {
  late final TextEditingController _name;
  late final TextEditingController _price;
  String _category = '';
  String? _subcategory;
  late bool _isLiquor;
  late bool _isComposable;
  late List<String> _baseCategories;
  late List<String> _defaultNotes;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _price = TextEditingController(text: e == null ? '' : '${e.price}');
    _category = e?.category ?? '';
    _subcategory = e?.subcategory;
    _isLiquor = e?.isLiquor ?? false;
    _isComposable = e?.isComposable ?? false;
    _baseCategories = [...?e?.baseCategories];
    _defaultNotes = [...?e?.defaultNotes];
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  /// Orden configurado + categorías que existan en productos y falten.
  List<String> _categories(List<String> order) {
    final fromProducts = <String>{for (final p in widget.allProducts) p.category};
    return [...order, ...fromProducts.where((c) => !order.contains(c))];
  }

  List<String> _subcategories() {
    final set = <String>{
      for (final p in widget.allProducts)
        if (p.category == _category && p.subcategory != null) p.subcategory!,
      if (_subcategory != null) _subcategory!,
    };
    return set.toList()..sort(_compareEs);
  }

  Future<void> _newCategory() async {
    final name = await showPwaNamePrompt(context: context, title: 'Nueva categoría');
    if (name == null) return;
    ref.read(categoryOrderProvider.notifier).add(name);
    setState(() {
      _category = name;
      _subcategory = null;
    });
  }

  Future<void> _newSubcategory() async {
    final name = await showPwaNamePrompt(context: context, title: 'Nueva subcategoría');
    if (name == null) return;
    setState(() => _subcategory = name);
  }

  Future<void> _newNote() async {
    final note = await showPwaNamePrompt(context: context, title: 'Nueva nota predeterminada');
    if (note == null || _defaultNotes.contains(note)) return;
    setState(() => _defaultNotes.add(note));
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final price = int.tryParse(_price.text) ?? 0;
    if (name.isEmpty || price <= 0) {
      AppToast.error(context, 'Ingresa nombre y precio válidos.');
      return;
    }
    final category = _category.trim();
    if (category.isEmpty) {
      AppToast.error(context, 'Elige o crea una categoría.');
      return;
    }
    setState(() => _saving = true);
    final repo = ref.read(productRepositoryProvider);
    final baseCategories = _isComposable ? _baseCategories : <String>[];
    final existing = widget.existing;
    final result = existing != null
        ? await repo.updateProduct(
            id: existing.id,
            name: name,
            price: price,
            category: category,
            subcategory: _subcategory,
            isLiquor: _isLiquor,
            isComposable: _isComposable,
            baseCategories: baseCategories,
            defaultNotes: _defaultNotes,
          )
        : await repo.addProduct(
            name: name,
            price: price,
            category: category,
            subcategory: _subcategory,
            isLiquor: _isLiquor,
            isComposable: _isComposable,
            baseCategories: baseCategories,
            defaultNotes: _defaultNotes,
          );
    if (!mounted) return;
    if (result case Err(:final failure)) {
      setState(() => _saving = false);
      AppToast.error(context, failure.message);
      return;
    }
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null) return;
    final ok = await showPwaConfirm(
      context: context,
      title: 'Eliminar producto',
      message: '¿Eliminar "${existing.name}" del menú?',
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    final result = await ref.read(productRepositoryProvider).deleteProduct(existing.id);
    if (!mounted) return;
    if (result case Err(:final failure)) {
      setState(() => _saving = false);
      AppToast.error(context, failure.message);
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final categories = _categories(ref.watch(categoryOrderProvider));
    final subcategories = _subcategories();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _isEdit ? 'Editar producto' : 'Nuevo producto',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              InkWell(
                onTap: () => Navigator.of(context).pop(),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(LucideIcons.x, size: 20, color: scheme.onSurface),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          PwaTextField(
            controller: _name,
            hint: 'Nombre',
            textCapitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 16),
          PwaTextField(
            controller: _price,
            hint: 'Precio',
            prefix: '\$',
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          const SizedBox(height: 16),
          const _FieldLabel('Categoría'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final c in categories)
                PwaPill(
                  label: c,
                  selected: _category == c,
                  onTap: () => setState(() {
                    _category = c;
                    _subcategory = null;
                  }),
                ),
              PwaPill(
                label: 'Nueva',
                icon: LucideIcons.plus,
                outlineOnly: true,
                onTap: _newCategory,
              ),
            ],
          ),
          const SizedBox(height: 16),
          const _FieldLabel('Subcategoría (opcional)'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              PwaPill(
                label: 'Ninguna',
                selected: _subcategory == null,
                onTap: () => setState(() => _subcategory = null),
              ),
              for (final s in subcategories)
                PwaPill(
                  label: s,
                  selected: _subcategory == s,
                  onTap: () => setState(() => _subcategory = s),
                ),
              PwaPill(
                label: 'Nueva',
                icon: LucideIcons.plus,
                outlineOnly: true,
                onTap: _newSubcategory,
              ),
            ],
          ),
          const SizedBox(height: 16),
          _CheckRow(
            title: 'Es licor (botella)',
            subtitle: 'Suma a la deuda del local, no al saldo',
            value: _isLiquor,
            color: AppColors.statusPurple,
            onChanged: (v) => setState(() => _isLiquor = v),
          ),
          const SizedBox(height: 16),
          _CheckRow(
            title: 'Es combinable (elige base)',
            subtitle: 'Ej. Michelada: al agregar se elige cerveza o soda',
            value: _isComposable,
            color: AppColors.primary,
            onChanged: (v) => setState(() => _isComposable = v),
          ),
          if (_isComposable) ...[
            const SizedBox(height: 16),
            const _FieldLabel('Categorías-base'),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final c in categories.where((c) => c != _category))
                  PwaPill(
                    label: c,
                    selected: _baseCategories.contains(c),
                    onTap: () => setState(() {
                      if (!_baseCategories.remove(c)) _baseCategories.add(c);
                    }),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          const _FieldLabel('Notas predeterminadas (modificadores rápidos)'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < _defaultNotes.length; i++)
                PwaPill(
                  label: _defaultNotes[i],
                  onDelete: () => setState(() => _defaultNotes.removeAt(i)),
                ),
              PwaPill(
                label: 'Agregar nota',
                icon: LucideIcons.plus,
                outlineOnly: true,
                onTap: _newNote,
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.5),
                foregroundColor: Colors.white,
                disabledForegroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(LucideIcons.check, size: 18),
              label: Text(
                _isEdit ? 'Guardar cambios' : 'Crear producto',
                style: const TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          if (_isEdit)
            TextButton.icon(
              onPressed: _saving ? null : _delete,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.statusRed,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              icon: const Icon(LucideIcons.trash2, size: 16),
              label: const Text(
                'Eliminar producto',
                style: TextStyle(fontFamily: 'Nunito', fontSize: 14, fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }
}

/// Orden alfabético en español (sin distinguir mayúsculas ni tildes), como
/// `localeCompare(..., 'es')` de la PWA.
int _compareEs(String a, String b) => _fold(a).compareTo(_fold(b));

String _fold(String s) {
  const from = 'áàäâéèëêíìïîóòöôúùüûñ';
  const to = 'aaaaeeeeiiiioooouuuun';
  final buffer = StringBuffer();
  for (final rune in s.toLowerCase().runes) {
    final ch = String.fromCharCode(rune);
    final i = from.indexOf(ch);
    buffer.write(i >= 0 ? to[i] : ch);
  }
  return buffer.toString();
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontFamily: 'Nunito',
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.primary,
        ),
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.color,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final Color color;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 20,
            height: 20,
            child: Checkbox(
              value: value,
              onChanged: (v) => onChanged(v ?? false),
              activeColor: color,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              side: BorderSide(color: scheme.outline, width: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

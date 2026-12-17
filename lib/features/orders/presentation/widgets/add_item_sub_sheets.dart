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
import '../../../products/domain/entities/product_entity.dart';
import '../../domain/entities/order_item_entity.dart';

// Sub-hojas del flujo "Agregar a la Mesa", iguales a las de la PWA
// (components/add-item/*). Se muestran dentro de `showPwaSheet`.

// ── Modelo y helpers ──────────────────────────────────────────────────────────

/// Línea del carrito del sheet de agregar.
class CartEntry {
  CartEntry({
    required this.name,
    required this.price,
    required this.category,
    this.quantity = 1,
    this.note,
    this.menuCategory,
    this.subcategory,
  });

  final String name;
  final int price;
  final ProductCategory category;
  int quantity;
  String? note;
  final String? menuCategory;
  final String? subcategory;
}

/// "Cerveza Águila" → "Águila"; "Soda Hatsu Sola" → "Hatsu".
String baseLabel(String name) => name
    .replaceFirst(RegExp(r'^(Cerveza|Soda|Gaseosa)\s+'), '')
    .replaceFirst(RegExp(r'\s+Sola$'), '')
    .trim();

String baseGroupTitle(String category) {
  final c = category.toLowerCase();
  if (c.contains('fría') || c.contains('cerve')) return 'CERVEZA';
  if (c.contains('gaseosa') || c.contains('soda')) return 'SODA';
  return category.toUpperCase();
}

TextStyle _t(double size, FontWeight w, Color? c, {double? height}) =>
    TextStyle(
      fontFamily: 'Nunito',
      fontSize: size,
      fontWeight: w,
      height: height,
      color: c,
    );

Color _card(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? AppColors.darkCard
        : AppColors.lightCard;

/// Etiqueta de sección: 11 black, tracking ancho, color primario.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      text,
      style: _t(11, FontWeight.w900, AppColors.primary, height: 1.45)
          .copyWith(letterSpacing: 0.55),
    );
    if (icon == null) return label;
    return Row(
      children: [
        Icon(icon, size: 15, color: AppColors.primary),
        const SizedBox(width: 6),
        label,
      ],
    );
  }
}

/// Chip de nota/modificador (seleccionable).
class _NoteChip extends StatelessWidget {
  const _NoteChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : _card(context),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.primary : scheme.outline,
          ),
        ),
        child: Text(
          label,
          style: _t(12, FontWeight.w700,
              selected ? Colors.white : scheme.onSurface, height: 1.45),
        ),
      ),
    );
  }
}

class _CloseButton extends StatelessWidget {
  const _CloseButton({this.padding = 8});

  final double padding;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => Navigator.of(context).pop(),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: EdgeInsets.all(padding),
        child: Icon(LucideIcons.x,
            size: 20, color: Theme.of(context).colorScheme.onSurface),
      ),
    );
  }
}

/// Selector de cantidad redondo de 36 px (− n +).
class _QtyStepper extends StatelessWidget {
  const _QtyStepper({required this.qty, required this.onChanged});

  final int qty;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget round(IconData icon, VoidCallback? tap, Color border, Color fg) {
      return Opacity(
        opacity: tap == null ? 0.35 : 1,
        child: InkWell(
          onTap: tap,
          customBorder: const CircleBorder(),
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: border),
            ),
            child: Icon(icon, size: 16, color: fg),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        round(LucideIcons.minus, qty > 1 ? () => onChanged(qty - 1) : null,
            scheme.outline, scheme.onSurface),
        SizedBox(
          width: 24,
          child: Text('$qty',
              textAlign: TextAlign.center,
              style: _t(18, FontWeight.w800, scheme.onSurface)),
        ),
        round(LucideIcons.plus, () => onChanged(qty + 1), AppColors.primary,
            AppColors.primary),
      ],
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.fontSize = 15,
    this.height = 52,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final double fontSize;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: Material(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: height,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: Colors.white),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _t(fontSize, FontWeight.w800, Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Base de producto combinable (Micheladas) ──────────────────────────────────

class ComposableBaseContent extends StatefulWidget {
  const ComposableBaseContent({
    super.key,
    required this.product,
    required this.available,
    required this.onPick,
  });

  final ProductEntity product;

  /// Productos disponibles del menú (de aquí salen las bases).
  final List<ProductEntity> available;

  /// Se llama con la base elegida, su categoría y el modificador (si hay).
  final void Function(ProductEntity base, String baseCategory, String? note)
      onPick;

  @override
  State<ComposableBaseContent> createState() => _ComposableBaseContentState();
}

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
                child: const Icon(LucideIcons.beer,
                    size: 22, color: AppColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name,
                        style: _t(18, FontWeight.w700, scheme.onSurface,
                            height: 1.4)),
                    Text('Elige la base · ${p.price.toCop}',
                        style: _t(13, FontWeight.w700, AppColors.primary,
                            height: 1.4)),
                  ],
                ),
              ),
              const _CloseButton(),
            ],
          ),
          if (p.defaultNotes.isNotEmpty) ...[
            const SizedBox(height: 16),
            const _SectionLabel('MODIFICADOR / ESCARCHADO (OPCIONAL)'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final n in p.defaultNotes)
                  _NoteChip(
                    label: n,
                    selected: _note == n,
                    onTap: () => setState(() => _note = _note == n ? null : n),
                  ),
              ],
            ),
          ],
          for (final baseCat in p.baseCategories) ...[
            const SizedBox(height: 16),
            _SectionLabel(baseGroupTitle(baseCat),
                icon: groupIcon(baseGroupTitle(baseCat))),
            const SizedBox(height: 8),
            _BaseGrid(
              options: widget.available
                  .where((x) => x.category == baseCat)
                  .toList(),
              onPick: (opt) {
                Navigator.of(context).pop();
                widget.onPick(opt, baseCat, _note);
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _BaseGrid extends StatelessWidget {
  const _BaseGrid({required this.options, required this.onPick});

  final List<ProductEntity> options;
  final void Function(ProductEntity) onPick;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget cell(ProductEntity opt) => InkWell(
          onTap: () => onPick(opt),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: _card(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.outline),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    baseLabel(opt.name),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _t(13.5, FontWeight.w700, scheme.onSurface),
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(LucideIcons.plus, size: 16, color: AppColors.primary),
              ],
            ),
          ),
        );

    return Column(
      children: [
        for (var i = 0; i < options.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: cell(options[i])),
              const SizedBox(width: 10),
              Expanded(
                child: i + 1 < options.length
                    ? cell(options[i + 1])
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

// ── Cantidad y notas rápidas ──────────────────────────────────────────────────

class QuickNoteContent extends StatefulWidget {
  const QuickNoteContent({
    super.key,
    required this.product,
    required this.onAdd,
  });

  final ProductEntity product;
  final void Function(int qty, String? note) onAdd;

  @override
  State<QuickNoteContent> createState() => _QuickNoteContentState();
}

class _QuickNoteContentState extends State<QuickNoteContent> {
  final _noteCtrl = TextEditingController();
  final _selected = <String>[];
  int _qty = 1;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final parts = [..._selected];
    final custom = _noteCtrl.text.trim();
    if (custom.isNotEmpty && !parts.contains(custom)) parts.add(custom);
    widget.onAdd(_qty, parts.isEmpty ? null : parts.join(', '));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = widget.product;
    final noNotes = _selected.isEmpty && _noteCtrl.text.trim().isEmpty;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name,
                        style: _t(18, FontWeight.w700, scheme.onSurface,
                            height: 1.4)),
                    Text('${p.price.toCop} · Personalizar',
                        style: _t(13, FontWeight.w700, AppColors.primary,
                            height: 1.4)),
                  ],
                ),
              ),
              const _CloseButton(padding: 4),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Cantidad',
                  style: _t(15, FontWeight.w700, scheme.onSurface)),
              _QtyStepper(
                  qty: _qty, onChanged: (v) => setState(() => _qty = v)),
            ],
          ),
          if (p.defaultNotes.isNotEmpty) ...[
            const SizedBox(height: 16),
            const _SectionLabel('MODIFICADORES RÁPIDOS'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final n in p.defaultNotes)
                  _NoteChip(
                    label: n,
                    selected: _selected.contains(n),
                    onTap: () => setState(() {
                      _selected.contains(n)
                          ? _selected.remove(n)
                          : _selected.add(n);
                    }),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          const _SectionLabel('NOTA PERSONALIZADA (OPCIONAL)'),
          const SizedBox(height: 6),
          PwaTextField(
            controller: _noteCtrl,
            hint: 'Ej: sin hielo, vaso escarchado...',
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 16),
          _PrimaryButton(
            icon: LucideIcons.check,
            label: noNotes
                ? 'Agregar sin notas ($_qty)'
                : 'Agregar con nota ($_qty)',
            onTap: _submit,
          ),
        ],
      ),
    );
  }
}

// ── Producto fuera del menú ───────────────────────────────────────────────────

class CustomItemContent extends ConsumerStatefulWidget {
  const CustomItemContent({
    super.key,
    required this.onAdd,
    required this.onPickCatalog,
  });

  final void Function(
      String name, int price, int qty, String? note, bool isLiquor) onAdd;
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
          category:
              _isLiquor ? ProductCategory.liquor : ProductCategory.standard,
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
                    style: _t(18, FontWeight.w700, scheme.onSurface,
                        height: 1.4)),
              ),
              const _CloseButton(padding: 4),
            ],
          ),
          if (catalog.isNotEmpty) ...[
            const SizedBox(height: 12),
            const _SectionLabel('ACCESO RÁPIDO'),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final p in catalog)
                  _NoteChip(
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
              _QtyStepper(
                  qty: _qty, onChanged: (v) => setState(() => _qty = v)),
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
                        style: _t(14, FontWeight.w700, scheme.onSurface)),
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
                        const Icon(LucideIcons.bookmarkPlus,
                            size: 16, color: AppColors.primary),
                        const SizedBox(width: 6),
                        Text('Guardar',
                            style: _t(13, FontWeight.w700, AppColors.primary)),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: _PrimaryButton(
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

// ── "Tu pedido" ───────────────────────────────────────────────────────────────

class CartReviewContent extends StatelessWidget {
  const CartReviewContent({
    super.key,
    required this.cart,
    required this.count,
    required this.total,
    required this.submitting,
    required this.onChangeQty,
    required this.onEditNote,
    required this.onSubmit,
  });

  final List<CartEntry> cart;
  final int count;
  final int total;
  final bool submitting;
  final void Function(CartEntry entry, int delta) onChangeQty;
  final void Function(CartEntry entry) onEditNote;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget qtyButton(IconData icon, VoidCallback tap) => InkWell(
          onTap: tap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: scheme.outline),
            ),
            child: Icon(icon, size: 14, color: scheme.onSurface),
          ),
        );

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Tu pedido',
                    style: _t(18, FontWeight.w700, scheme.onSurface,
                        height: 1.4)),
              ),
              const _CloseButton(padding: 4),
            ],
          ),
          const SizedBox(height: 12),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: cart.length,
              separatorBuilder: (_, __) =>
                  Divider(height: 1, thickness: 1, color: scheme.outline),
              itemBuilder: (_, i) {
                final e = cart[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _t(14, FontWeight.w700, scheme.onSurface,
                                    height: 1.45)),
                            Text((e.price * e.quantity).toCop,
                                style: _t(12, FontWeight.w600,
                                    scheme.onSurfaceVariant,
                                    height: 1.33)),
                            if (e.note != null)
                              Text('↳ ${e.note}',
                                  style: _t(12, FontWeight.w400,
                                          AppColors.primary, height: 1.33)
                                      .copyWith(fontStyle: FontStyle.italic)),
                          ],
                        ),
                      ),
                      Tooltip(
                        message: 'Editar nota',
                        child: InkWell(
                          onTap: () => onEditNote(e),
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Icon(LucideIcons.penLine,
                                size: 16, color: scheme.onSurface),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      qtyButton(LucideIcons.minus, () => onChangeQty(e, -1)),
                      SizedBox(
                        width: 24,
                        child: Text('${e.quantity}',
                            textAlign: TextAlign.center,
                            style: _t(14, FontWeight.w800, scheme.onSurface)),
                      ),
                      qtyButton(LucideIcons.plus, () => onChangeQty(e, 1)),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.only(top: 12),
            decoration:
                BoxDecoration(border: Border(top: BorderSide(color: scheme.outline))),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Total',
                        style: _t(15, FontWeight.w700, scheme.onSurface)),
                    Text(total.toCop,
                        style: _t(18, FontWeight.w800, AppColors.secondaryDark)),
                  ],
                ),
                const SizedBox(height: 12),
                _PrimaryButton(
                  icon: LucideIcons.check,
                  label: 'Agregar a la mesa ($count)',
                  onTap: (cart.isEmpty || submitting) ? null : onSubmit,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Editar nota de una línea del pedido ───────────────────────────────────────

/// Devuelve el texto (puede ser vacío para quitar la nota) o null si se cancela.
class EditCartNoteContent extends StatefulWidget {
  const EditCartNoteContent({
    super.key,
    required this.name,
    required this.initial,
  });

  final String name;
  final String initial;

  @override
  State<EditCartNoteContent> createState() => _EditCartNoteContentState();
}

class _EditCartNoteContentState extends State<EditCartNoteContent> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.name,
              style: _t(15, FontWeight.w700, scheme.onSurface, height: 1.5)),
          const SizedBox(height: 12),
          PwaTextField(
            controller: _ctrl,
            hint: 'Ej: sin hielo, con limón...',
            autofocus: true,
            onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(
                  foregroundColor: scheme.onSurfaceVariant,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                ),
                child: Text('Cancelar', style: _t(14, FontWeight.w700, null)),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(_ctrl.text.trim()),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text('Guardar',
                    style: _t(14, FontWeight.w800, Colors.white)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

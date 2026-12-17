import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/settings/bar_settings_provider.dart';
import '../../../../core/settings/category_icon_provider.dart';
import '../../../../core/settings/category_order_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../catalog/domain/entities/catalog_product.dart';
import '../../../catalog/presentation/providers/catalog_providers.dart';
import '../../../products/domain/entities/product_entity.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../providers/order_providers.dart';
import '../../domain/entities/order_item_entity.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

/// Modal "Agregar a la Mesa" — diseño tipo dashboard:
/// header con mesa/bar, buscador, chips de categoría CON ícono (todas
/// visibles), lista de productos con botón "+", tarjeta "¿Algo fuera del
/// menú?" y barra inferior con total + "Ver pedido (N)".
class AddItemBottomSheet extends ConsumerStatefulWidget {
  const AddItemBottomSheet({
    super.key,
    required this.tableSessionId,
    required this.onAdd,
  });

  final int tableSessionId;
  final void Function(AddItemParams params) onAdd;

  static Future<void> show({
    required BuildContext context,
    required int tableSessionId,
    required void Function(AddItemParams params) onAdd,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      constraints: const BoxConstraints(maxWidth: 540),
      builder: (_) => AddItemBottomSheet(
        tableSessionId: tableSessionId,
        onAdd: onAdd,
      ),
    );
  }

  @override
  ConsumerState<AddItemBottomSheet> createState() =>
      _AddItemBottomSheetState();
}

class _AddItemBottomSheetState extends ConsumerState<AddItemBottomSheet> {
  final _srchCtrl = TextEditingController();
  final _listCtrl = ScrollController();
  final _stripCtrl = ScrollController();
  final Map<String, GlobalKey> _chipKeys = {};
  int _dir = 0; // dirección del último cambio de categoría (-1, 0, 1)
  Offset? _touchStart;

  String? _selectedMenuCat; // se auto-selecciona la primera al cargar
  String? _selectedSubcat;
  String _searchQuery = '';
  bool _isSubmitting = false;
  final _cart = <_CartEntry>[];
  ProductEntity? _lastAddedProduct;

  @override
  void dispose() {
    _srchCtrl.dispose();
    _listCtrl.dispose();
    _stripCtrl.dispose();
    super.dispose();
  }

  // ── Cart ──────────────────────────────────────────────────────────────────

  int get _cartCount => _cart.fold(0, (s, e) => s + e.quantity);
  int get _cartTotal => _cart.fold(0, (s, e) => s + e.price * e.quantity);

  void _addToCart(String name, int price, ProductCategory category,
      {int qty = 1, String? note, String? menuCategory, String? subcategory}) {
    HapticFeedback.lightImpact();
    final cleanNote = (note == null || note.trim().isEmpty) ? null : note.trim();
    setState(() {
      final idx = _cart.indexWhere((e) => e.name == name && e.note == cleanNote);
      if (idx >= 0) {
        _cart[idx].quantity += qty;
      } else {
        _cart.add(_CartEntry(
            name: name,
            price: price,
            category: category,
            quantity: qty,
            note: cleanNote,
            menuCategory: menuCategory,
            subcategory: subcategory));
      }
    });
  }

  void _changeCartQty(_CartEntry entry, int delta) {
    setState(() {
      final idx = _cart.indexOf(entry);
      if (idx < 0) return;
      final newQty = entry.quantity + delta;
      if (newQty <= 0) {
        _cart.removeAt(idx);
      } else {
        entry.quantity = newQty;
      }
    });
  }

  void _setCartNote(_CartEntry entry, String? note) {
    setState(() {
      final clean = (note == null || note.trim().isEmpty) ? null : note.trim();
      entry.note = clean;
    });
  }

  void _submitCart() {
    if (_cart.isEmpty || _isSubmitting) return;
    setState(() => _isSubmitting = true);
    for (final e in _cart) {
      widget.onAdd(AddItemParams(
        tableSessionId: widget.tableSessionId,
        productName: e.name,
        price: e.price,
        quantity: e.quantity,
        category: e.category,
        note: e.note,
        menuCategory: e.menuCategory,
        subcategory: e.subcategory,
      ));
    }
    Navigator.of(context).pop();
  }

  // ── Product pick ──────────────────────────────────────────────────────────

  void _pickProduct(ProductEntity p) {
    if (!p.isAvailable) return;
    if (p.isComposable && p.baseCategories.isNotEmpty) {
      _pickComposableBase(p);
      return;
    }
    _addToCart(p.name, p.price,
        p.isLiquor ? ProductCategory.liquor : ProductCategory.standard,
        menuCategory: p.category,
        subcategory: p.subcategory);
    if (p.defaultNotes.isNotEmpty) {
      setState(() => _lastAddedProduct = p);
    }
  }

  void _openQuickNoteSheet(ProductEntity p) {
    if (!p.isAvailable) return;
    if (p.isComposable && p.baseCategories.isNotEmpty) {
      _pickComposableBase(p);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _QuickNoteSheet(
        product: p,
        onAdd: (qty, note) {
          _addToCart(
            p.name,
            p.price,
            p.isLiquor ? ProductCategory.liquor : ProductCategory.standard,
            qty: qty,
            note: note,
            menuCategory: p.category,
            subcategory: p.subcategory,
          );
        },
      ),
    );
  }

  void _applyNoteToLastAdded(String note) {
    if (_lastAddedProduct == null) return;
    final name = _lastAddedProduct!.name;
    HapticFeedback.selectionClick();
    setState(() {
      final idx = _cart.lastIndexWhere((e) => e.name == name);
      if (idx >= 0) {
        final item = _cart[idx];
        if (item.quantity > 1) {
          item.quantity -= 1;
          _addToCart(
            item.name,
            item.price,
            item.category,
            qty: 1,
            note: note,
            menuCategory: item.menuCategory,
            subcategory: item.subcategory,
          );
        } else {
          item.note = (item.note == null || item.note!.isEmpty)
              ? note
              : '${item.note}, $note';
        }
      }
      _lastAddedProduct = null;
    });
    AppToast.success(context, 'Nota aplicada: "$note"');
  }

  /// Selector de base para un producto combinable (ej. Michelada → cerveza/soda).
  void _pickComposableBase(ProductEntity p) {
    final all = ref.read(productsProvider).valueOrNull ?? [];
    final isDark = Theme.of(context).brightness == Brightness.dark;

    IconData groupIcon(String cat) {
      final title = _baseGroupTitle(cat);
      if (title == 'CERVEZA') return LucideIcons.beer;
      if (title == 'SODA') return LucideIcons.cupSoda;
      return LucideIcons.martini;
    }

    String? selectedNote;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setBaseState) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 5,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color:
                          isDark ? AppColors.darkOutline : AppColors.lightOutline,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                // ── Encabezado ─────────────────────────────────────────
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(LucideIcons.martini,
                          color: AppColors.primary, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.name, style: AppTextStyles.headlineSmall),
                          Text(
                            'Elige la base  ·  ${p.price.toCop}',
                            style: AppTextStyles.labelMedium
                                .copyWith(color: AppColors.primary),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(LucideIcons.x),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // ── Modificadores / Escarchado (opcional) ───────────────
                if (p.defaultNotes.isNotEmpty) ...[
                  Row(
                    children: [
                      const Icon(LucideIcons.slidersHorizontal,
                          size: 15, color: AppColors.primary),
                      const SizedBox(width: 6),
                      Text('MODIFICADOR / ESCARCHADO (OPCIONAL)',
                          style: AppTextStyles.statusBadge
                              .copyWith(color: AppColors.primary)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final note in p.defaultNotes)
                        FilterChip(
                          label: Text(note, style: AppTextStyles.labelSmall),
                          selected: selectedNote == note,
                          onSelected: (sel) {
                            setBaseState(() {
                              selectedNote = sel ? note : null;
                            });
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],

                // ── Grupos de base ─────────────────────────────────────
                for (final baseCat in p.baseCategories) ...[
                  Row(
                    children: [
                      Icon(groupIcon(baseCat),
                          size: 16, color: AppColors.primary),
                      const SizedBox(width: 6),
                      Text(_baseGroupTitle(baseCat),
                          style: AppTextStyles.statusBadge
                              .copyWith(color: AppColors.primary)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      mainAxisExtent: 50,
                    ),
                    itemCount: all
                        .where((x) => x.category == baseCat && x.isAvailable)
                        .length,
                    itemBuilder: (_, i) {
                      final opt = all
                          .where((x) => x.category == baseCat && x.isAvailable)
                          .elementAt(i);
                      return InkWell(
                        borderRadius:
                            BorderRadius.circular(AppDimensions.radiusLg),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _addToCart(
                            '${_composedPrefix(p.name)} · ${_baseLabel(opt.name)}',
                            p.price,
                            ProductCategory.standard,
                            note: selectedNote,
                            menuCategory: p.category,
                            subcategory: baseCat,
                          );
                        },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.darkSurfaceVariant
                              : AppColors.lightSurface,
                          borderRadius:
                              BorderRadius.circular(AppDimensions.radiusLg),
                          border: Border.all(
                            color: isDark
                                ? AppColors.darkOutline
                                : AppColors.lightOutline,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _baseLabel(opt.name),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.bodyMedium.copyWith(
                                  color: isDark
                                      ? AppColors.darkOnSurface
                                      : AppColors.lightOnSurface,
                                ),
                              ),
                            ),
                            const Icon(LucideIcons.plus,
                                color: AppColors.primary, size: 18),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 14),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

  String _baseLabel(String name) => name
      .replaceFirst(RegExp(r'^(Cerveza|Soda|Gaseosa)\s+'), '')
      .replaceFirst(RegExp(r'\s+Sola$'), '')
      .trim();

  /// Nombre compacto de la línea compuesta: "Michelada de Cerveza" → "M. Cerveza"
  /// (así "M. Cerveza · Águila Light" cabe en el tiquete).
  String _composedPrefix(String productName) => productName
      .replaceFirst(RegExp(r'^Michelada\s+(de\s+)?', caseSensitive: false), 'M. ')
      .trim();

  String _baseGroupTitle(String category) {
    final c = category.toLowerCase();
    if (c.contains('fría') || c.contains('cerve')) return 'CERVEZA';
    if (c.contains('gaseosa') || c.contains('soda')) return 'SODA';
    return category.toUpperCase();
  }

  // ── Custom item ("¿Algo fuera del menú?") ─────────────────────────────────

  void _openCustomForm() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _CustomItemSheet(
        onAdd: (name, price, qty, note, isLiquor) {
          _addToCart(
            name,
            price,
            isLiquor ? ProductCategory.liquor : ProductCategory.standard,
            qty: qty,
            note: note,
          );
        },
        onPickCatalog: (p) => _addToCart(p.name, p.price, p.category),
      ),
    );
  }

  // ── Ver pedido (carrito) ──────────────────────────────────────────────────

  void _openCart() {
    if (_cart.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          void refresh() {
            setSheetState(() {});
            setState(() {});
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Tu pedido', style: AppTextStyles.headlineSmall),
                  const SizedBox(height: 10),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final e in [..._cart])
                          _CartLine(
                            entry: e,
                            onMinus: () {
                              _changeCartQty(e, -1);
                              refresh();
                            },
                            onPlus: () {
                              _changeCartQty(e, 1);
                              refresh();
                            },
                            onNote: () async {
                              final note = await _promptNote(e);
                              if (note != null) {
                                _setCartNote(e, note.isEmpty ? null : note);
                                refresh();
                              }
                            },
                          ),
                      ],
                    ),
                  ),
                  const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Total', style: AppTextStyles.titleMedium),
                      Text(_cartTotal.toCop,
                          style: AppTextStyles.headlineSmall
                              .copyWith(color: AppColors.secondaryDark)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _cart.isEmpty
                        ? null
                        : () {
                            Navigator.of(ctx).pop();
                            _submitCart();
                          },
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    icon: const Icon(LucideIcons.check),
                    label: Text('Agregar a la mesa ($_cartCount)'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ).then((_) => setState(() {}));
  }

  Future<String?> _promptNote(_CartEntry entry) {
    final ctrl = TextEditingController(text: entry.note ?? '');
    final allProducts = ref.read(productsProvider).valueOrNull ?? [];
    final baseName = entry.name.split(' · ').first;
    final product = allProducts
        .where((p) => p.name == entry.name || p.name == baseName)
        .firstOrNull;
    final defaultNotes = product?.defaultNotes ?? const <String>[];

    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(entry.name,
              style: AppTextStyles.labelMedium,
              maxLines: 2,
              overflow: TextOverflow.ellipsis),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (defaultNotes.isNotEmpty) ...[
                  Text(
                    'OPCIONES RÁPIDAS',
                    style: AppTextStyles.statusBadge
                        .copyWith(color: AppColors.primary),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final n in defaultNotes)
                        ActionChip(
                          label: Text(n, style: AppTextStyles.labelSmall),
                          onPressed: () {
                            setDialogState(() {
                              final current = ctrl.text.trim();
                              if (current.isEmpty) {
                                ctrl.text = n;
                              } else if (!current.contains(n)) {
                                ctrl.text = '$current, $n';
                              }
                            });
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: ctrl,
                  autofocus: defaultNotes.isEmpty,
                  textCapitalization: TextCapitalization.sentences,
                  maxLines: 2,
                  minLines: 1,
                  decoration: const InputDecoration(
                    hintText: 'Ej: sin hielo, con limón, término medio...',
                    prefixIcon: Icon(LucideIcons.squarePen),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  // ── Navegación entre categorías ───────────────────────────────────────────

  void _selectCategory(String cat, List<String> categories) {
    final from =
        _selectedMenuCat == null ? -1 : categories.indexOf(_selectedMenuCat!);
    HapticFeedback.lightImpact();
    _srchCtrl.clear();
    setState(() {
      _dir = (categories.indexOf(cat) - from).sign;
      _searchQuery = '';
      _selectedMenuCat = cat;
      _selectedSubcat = null;
    });
    _afterFilterChange(centerCat: cat);
  }

  void _stepCategory(int delta, List<String> categories) {
    if (_searchQuery.trim().isNotEmpty || _selectedMenuCat == null) return;
    final i = categories.indexOf(_selectedMenuCat!) + delta;
    if (i < 0 || i >= categories.length) return;
    _selectCategory(categories[i], categories);
  }

  void _selectSubcategory(String? sub) {
    setState(() {
      _dir = 0;
      _selectedSubcat = sub;
    });
    _afterFilterChange();
  }

  /// Cada cambio de filtro arranca arriba y mantiene centrada la categoría activa.
  void _afterFilterChange({String? centerCat}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_listCtrl.hasClients) _listCtrl.jumpTo(0);
      final ctx = centerCat == null ? null : _chipKeys[centerCat]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.5,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _onPointerUp(PointerUpEvent e, List<String> categories) {
    final start = _touchStart;
    _touchStart = null;
    if (start == null) return;
    final dx = e.position.dx - start.dx;
    final dy = e.position.dy - start.dy;
    if (dx.abs() > 70 && dx.abs() > dy.abs() * 1.8) {
      _stepCategory(dx < 0 ? 1 : -1, categories);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final menuAll = ref.watch(productsProvider).valueOrNull ?? [];
    final available = menuAll.where((p) => p.isAvailable).toList();
    final icons = ref.watch(categoryIconsProvider);
    final order = ref.watch(categoryOrderProvider);
    final session = ref.watch(tableSessionByIdProvider(widget.tableSessionId));
    final barName = ref.watch(barNameProvider);

    // Todas las categorías con productos disponibles, en el orden configurado.
    final present = <String>{for (final p in available) p.category};
    final categories = <String>[
      ...order.where(present.contains),
      ...present.where((c) => !order.contains(c)),
    ];

    // Auto-seleccionar la primera categoría (o la primera si la actual ya no existe).
    if (categories.isNotEmpty &&
        (_selectedMenuCat == null || !categories.contains(_selectedMenuCat))) {
      _selectedMenuCat = categories.first;
    }

    final searching = _searchQuery.trim().isNotEmpty;
    final query = _searchQuery.toLowerCase();
    final shown = searching
        ? available.where((p) => p.name.toLowerCase().contains(query)).toList()
        : available.where((p) {
            if (p.category != _selectedMenuCat) return false;
            if (_selectedSubcat != null && p.subcategory != _selectedSubcat) {
              return false;
            }
            return true;
          }).toList();

    final subcats = searching || _selectedMenuCat == null
        ? const <String>[]
        : (available
            .where((p) =>
                p.category == _selectedMenuCat && p.subcategory != null)
            .map((p) => p.subcategory!)
            .toSet()
            .toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())));

    final uniformPrice = shown.length > 1 &&
            shown.every((p) => p.price == shown.first.price)
        ? shown.first.price
        : null;

    final catCounts = <String, int>{};
    for (final p in available) {
      catCounts[p.category] = (catCounts[p.category] ?? 0) + 1;
    }
    final subCounts = <String, int>{};
    if (_selectedMenuCat != null) {
      for (final p in available) {
        if (p.category == _selectedMenuCat && p.subcategory != null) {
          subCounts[p.subcategory!] = (subCounts[p.subcategory!] ?? 0) + 1;
        }
      }
    }
    final categoryTotal =
        _selectedMenuCat == null ? 0 : (catCounts[_selectedMenuCat!] ?? 0);
    final cartByCat = <String, int>{};
    for (final e in _cart) {
      final c = e.menuCategory;
      if (c != null) cartByCat[c] = (cartByCat[c] ?? 0) + e.quantity;
    }
    final gridKey = searching
        ? 'q:$_searchQuery'
        : '$_selectedMenuCat|${_selectedSubcat ?? ''}';

    final mq = MediaQuery.of(context);
    final keyboard = mq.viewInsets.bottom;
    final height = (mq.size.height * 0.92)
        .clamp(0.0, mq.size.height - mq.padding.top - keyboard);

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          border: Border(top: BorderSide(color: scheme.outline)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            // ── Asa ────────────────────────────────────────────────
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: 12, bottom: 4),
              decoration: BoxDecoration(
                color: scheme.onSurface.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(999),
              ),
            ),

            // ── Encabezado ─────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(LucideIcons.shoppingBag,
                        color: AppColors.primary, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Agregar a la Mesa',
                            style: _sheetText(18, FontWeight.w700,
                                scheme.onSurface, height: 1.4)),
                        Text(
                          session == null
                              ? barName
                              : '${session.inline}  ·  $barName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _sheetText(13, FontWeight.w700,
                              AppColors.primary, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(LucideIcons.x,
                          size: 20, color: scheme.onSurface),
                    ),
                  ),
                ],
              ),
            ),

            // ── Buscador ────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: _cardColor(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: scheme.outline),
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.search,
                        size: 18, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _srchCtrl,
                        style:
                            _sheetText(14, FontWeight.w600, scheme.onSurface),
                        cursorColor: AppColors.primary,
                        decoration: InputDecoration(
                          isCollapsed: true,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          hintText: 'Buscar producto...',
                          hintStyle: _sheetText(
                              14,
                              FontWeight.w600,
                              scheme.onSurfaceVariant.withValues(alpha: 0.6)),
                        ),
                        onChanged: (v) {
                          final was = _searchQuery.trim().isNotEmpty;
                          setState(() {
                            _searchQuery = v;
                            _dir = 0;
                          });
                          if (was != v.trim().isNotEmpty) _afterFilterChange();
                        },
                      ),
                    ),
                    if (_searchQuery.isNotEmpty)
                      InkWell(
                        onTap: () {
                          _srchCtrl.clear();
                          setState(() => _searchQuery = '');
                          _afterFilterChange();
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(LucideIcons.x,
                              size: 16, color: scheme.onSurface),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // ── Tira de categorías ──────────────────────────────────
            if (categories.isNotEmpty)
              _CategoryStrip(
                controller: _stripCtrl,
                categories: categories,
                selected: _selectedMenuCat,
                searching: searching,
                catCounts: catCounts,
                cartByCat: cartByCat,
                icons: icons,
                chipKeys: _chipKeys,
                onSelect: (c) => _selectCategory(c, categories),
              ),

            // ── Barra de filtro / subcategorías ─────────────────────
            _FilterBar(
              searching: searching,
              searchQuery: _searchQuery,
              selectedMenuCat: _selectedMenuCat,
              subcats: subcats,
              selectedSubcat: _selectedSubcat,
              categoryTotal: categoryTotal,
              subCounts: subCounts,
              uniformPrice: uniformPrice,
              shownCount: shown.length,
              onSelectSub: _selectSubcategory,
            ),

            // ── Catálogo (desliza ← → para cambiar de categoría) ────
            Expanded(
              child: Listener(
                onPointerDown: (e) => _touchStart = e.position,
                onPointerCancel: (_) => _touchStart = null,
                onPointerUp: (e) => _onPointerUp(e, categories),
                child: ListView(
                  controller: _listCtrl,
                  physics: const ClampingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      switchInCurve: Curves.easeOut,
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: Offset(_dir * 0.04, 0),
                            end: Offset.zero,
                          ).animate(anim),
                          child: child,
                        ),
                      ),
                      child: KeyedSubtree(
                        key: ValueKey(gridKey),
                        child: _ProductGrid(
                          shown: shown,
                          cart: _cart,
                          searching: searching,
                          searchQuery: _searchQuery,
                          hasUniformPrice: uniformPrice != null,
                          onPick: _pickProduct,
                          onQuickNote: _openQuickNoteSheet,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _OutOfMenuCard(onTap: _openCustomForm),
                  ],
                ),
              ),
            ),

            // ── Banner de modificador rápido ────────────────────────
            if (_lastAddedProduct != null &&
                _lastAddedProduct!.defaultNotes.isNotEmpty)
              _QuickNotesBanner(
                product: _lastAddedProduct!,
                onNoteTap: _applyNoteToLastAdded,
                onClose: () => setState(() => _lastAddedProduct = null),
              ),

            // ── Barra del pedido ────────────────────────────────────
            _CartBar(
              count: _cartCount,
              total: _cartTotal,
              onOpen: _cart.isEmpty ? null : _openCart,
            ),
          ],
        ),
      ),
    );
  }
}

TextStyle _sheetText(double size, FontWeight weight, Color? color,
        {double? height, bool tabular = false}) =>
    TextStyle(
      fontFamily: 'Nunito',
      fontSize: size,
      fontWeight: weight,
      height: height,
      color: color,
      fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
    );

/// `var(--card)` de la PWA.
Color _cardColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? AppColors.darkCard
        : AppColors.lightCard;

// ── Cart entry ────────────────────────────────────────────────────────────────

class _CartEntry {
  _CartEntry({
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

// ── Tira de categorías ────────────────────────────────────────────────────────

class _CategoryStrip extends StatelessWidget {
  const _CategoryStrip({
    required this.controller,
    required this.categories,
    required this.selected,
    required this.searching,
    required this.catCounts,
    required this.cartByCat,
    required this.icons,
    required this.chipKeys,
    required this.onSelect,
  });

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
    return ShaderMask(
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
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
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
    );
  }

  Widget _chip(BuildContext context, ColorScheme scheme, String cat) {
    final isSel = !searching && cat == selected;
    final fg = isSel ? const Color(0xFF241A05) : scheme.onSurface;
    final inCart = cartByCat[cat] ?? 0;
    final key = chipKeys.putIfAbsent(cat, () => GlobalKey());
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
            children: [
              Icon(categoryIconFor(icons, cat), size: 15, color: fg),
              const SizedBox(width: 6),
              Text(cat, style: _sheetText(13, FontWeight.w700, fg)),
              const SizedBox(width: 6),
              Text(
                '${catCounts[cat] ?? 0}',
                style: _sheetText(
                  11,
                  FontWeight.w800,
                  fg.withValues(alpha: isSel ? 0.7 : 0.55),
                  tabular: true,
                ),
              ),
              if (inCart > 0) ...[
                const SizedBox(width: 6),
                Container(
                  constraints:
                      const BoxConstraints(minWidth: 18, minHeight: 18),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSel ? const Color(0xFF241A05) : AppColors.primary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$inCart',
                    style: _sheetText(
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

class _FilterBar extends StatelessWidget {
  const _FilterBar({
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
        style: _sheetText(13, FontWeight.w800, scheme.onSurface),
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
                style: _sheetText(12, FontWeight.w700, AppColors.secondaryDark),
              ),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: _sheetText(15, FontWeight.w800, scheme.onSurface),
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
            style: _sheetText(12, FontWeight.w600, scheme.onSurfaceVariant,
                tabular: true),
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
          color: active
              ? AppColors.primary.withValues(alpha: 0.16)
              : Colors.transparent,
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
          style: _sheetText(12, FontWeight.w700, color),
        ),
      ),
    );
  }
}

// ── Grilla de productos ───────────────────────────────────────────────────────

class _ProductGrid extends StatelessWidget {
  const _ProductGrid({
    required this.shown,
    required this.cart,
    required this.searching,
    required this.searchQuery,
    required this.hasUniformPrice,
    required this.onPick,
    required this.onQuickNote,
  });

  final List<ProductEntity> shown;
  final List<_CartEntry> cart;
  final bool searching;
  final String searchQuery;
  final bool hasUniformPrice;
  final void Function(ProductEntity) onPick;
  final void Function(ProductEntity) onQuickNote;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (shown.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          searching
              ? 'Nada coincide con "$searchQuery".'
              : 'Sin productos disponibles aquí.',
          textAlign: TextAlign.center,
          style: _sheetText(14, FontWeight.w400, scheme.onSurfaceVariant),
        ),
      );
    }

    Widget card(ProductEntity p) {
      final inCart = cart
          .where((e) => e.name == p.name || e.name.startsWith('${p.name} ·'))
          .fold<int>(0, (s, e) => s + e.quantity);
      return _ProductCard(
        product: p,
        inCartQty: inCart,
        showPrice: !hasUniformPrice,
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
                  child: i + 1 < shown.length
                      ? card(shown[i + 1])
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.inCartQty,
    required this.showPrice,
    required this.onPick,
    required this.onQuickNote,
  });

  final ProductEntity product;
  final int inCartQty;
  final bool showPrice;
  final VoidCallback onPick;
  final VoidCallback onQuickNote;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final inCart = inCartQty > 0;
    final composable = product.isComposable;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _cardColor(context),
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
                          style: _sheetText(14, FontWeight.w700, scheme.onSurface,
                              height: 1.375),
                        ),
                      ),
                      if (inCart) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text('$inCartQty',
                              style: _sheetText(10, FontWeight.w900,
                                  Colors.white, height: 1.5)),
                        ),
                      ],
                    ],
                  ),
                  if (showPrice) ...[
                    const SizedBox(height: 4),
                    Text(
                      product.price.toCop,
                      style: _sheetText(
                        13,
                        FontWeight.w800,
                        product.isLiquor
                            ? AppColors.statusPurple
                            : AppColors.secondaryDark,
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
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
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
                              style: _sheetText(11, FontWeight.w700,
                                  scheme.onSurfaceVariant, height: 1.45)),
                        ],
                      ),
                    ),
                  ),
                )
              else
                Text('Elegir base',
                    style: _sheetText(11, FontWeight.w700, AppColors.primary)),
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
                      child: Icon(LucideIcons.plus,
                          size: 16, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── "¿Algo fuera del menú?" ───────────────────────────────────────────────────

class _OutOfMenuCard extends StatelessWidget {
  const _OutOfMenuCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      foregroundPainter: const _DashedRRectPainter(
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
              const Icon(LucideIcons.sparkles,
                  size: 20, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('¿Algo fuera del menú?',
                        style: _sheetText(14, FontWeight.w800, AppColors.primary,
                            height: 1.45)),
                    Text(
                      'Agrega un producto personalizado o desde acceso rápido',
                      style: _sheetText(
                          12, FontWeight.w400, scheme.onSurfaceVariant,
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

class _DashedRRectPainter extends CustomPainter {
  const _DashedRRectPainter({required this.color, required this.radius});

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
  bool shouldRepaint(_DashedRRectPainter old) =>
      old.color != color || old.radius != radius;
}

// ── Barra inferior del pedido ─────────────────────────────────────────────────

class _CartBar extends StatelessWidget {
  const _CartBar({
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
      padding: EdgeInsets.fromLTRB(
          16, 12, 16, 12 + MediaQuery.of(context).viewPadding.bottom),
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
            child: const Icon(LucideIcons.shoppingBag,
                size: 20, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count producto${count == 1 ? '' : 's'}',
                  style: _sheetText(12, FontWeight.w600, scheme.onSurfaceVariant,
                      height: 1.33),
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
                  style: _sheetText(14, FontWeight.w800, scheme.onSurface,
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
                    style: _sheetText(14, FontWeight.w800, Colors.white),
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

// ── Cart line (dentro de "Ver pedido") ────────────────────────────────────────

class _CartLine extends StatelessWidget {
  const _CartLine({
    required this.entry,
    required this.onMinus,
    required this.onPlus,
    required this.onNote,
  });

  final _CartEntry entry;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final VoidCallback onNote;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.name, style: AppTextStyles.bodyLarge),
                Text(
                  (entry.price * entry.quantity).toCop,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: isDark
                        ? AppColors.secondaryLight
                        : AppColors.secondaryDark,
                  ),
                ),
                if (entry.note != null)
                  Text(
                    '↳ ${entry.note}',
                    style: AppTextStyles.bodySmall.copyWith(
                      fontStyle: FontStyle.italic,
                      color: AppColors.statusOrange,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            onPressed: onNote,
            visualDensity: VisualDensity.compact,
            icon: const Icon(LucideIcons.stickyNote, size: 20),
            tooltip: 'Nota',
          ),
          IconButton(
            onPressed: onMinus,
            visualDensity: VisualDensity.compact,
            icon: const Icon(LucideIcons.circleMinus, size: 22),
          ),
          Text('${entry.quantity}', style: AppTextStyles.titleMedium),
          IconButton(
            onPressed: onPlus,
            visualDensity: VisualDensity.compact,
            icon: const Icon(LucideIcons.circlePlus,
                size: 22, color: AppColors.primary),
          ),
        ],
      ),
    );
  }
}

// ── Custom item sheet ─────────────────────────────────────────────────────────

class _CustomItemSheet extends ConsumerStatefulWidget {
  const _CustomItemSheet({required this.onAdd, required this.onPickCatalog});

  final void Function(
      String name, int price, int qty, String? note, bool isLiquor) onAdd;
  final void Function(CatalogProduct) onPickCatalog;

  @override
  ConsumerState<_CustomItemSheet> createState() => _CustomItemSheetState();
}

class _CustomItemSheetState extends ConsumerState<_CustomItemSheet> {
  final _formKey = GlobalKey<FormState>();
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

  int? get _parsedPrice => int.tryParse(_price.text.replaceAll('.', ''));

  void _add() {
    if (!_formKey.currentState!.validate()) return;
    final price = _parsedPrice;
    if (price == null || price <= 0) return;
    final note = _note.text.trim();
    widget.onAdd(
      _name.text.trim(),
      price,
      _qty,
      note.isEmpty ? null : note,
      _isLiquor,
    );
    Navigator.of(context).pop();
  }

  Future<void> _saveToCatalog() async {
    final name = _name.text.trim();
    final price = _parsedPrice;
    if (name.isEmpty || price == null || price <= 0) return;
    await ref.read(catalogProvider.notifier).save(CatalogProduct(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          name: name,
          price: price,
          category:
              _isLiquor ? ProductCategory.liquor : ProductCategory.standard,
        ));
    if (mounted) {
      AppToast.success(context, '"$name" guardado en acceso rápido.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider).valueOrNull ?? [];

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Fuera del menú', style: AppTextStyles.headlineSmall),
              const SizedBox(height: 14),

              // Acceso rápido (personalizados guardados).
              if (catalog.isNotEmpty) ...[
                Text('ACCESO RÁPIDO',
                    style: AppTextStyles.statusBadge
                        .copyWith(color: AppColors.primary)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final p in catalog)
                      ActionChip(
                        label: Text('${p.name} · ${p.price.toCop}',
                            style: AppTextStyles.labelSmall),
                        onPressed: () {
                          widget.onPickCatalog(p);
                          Navigator.of(context).pop();
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
              ],

              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nombre'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Requerido' : null,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _price,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                          labelText: 'Precio', prefixText: '\$ '),
                      validator: (v) {
                        final n = int.tryParse((v ?? '').replaceAll('.', ''));
                        return (n == null || n <= 0) ? 'Inválido' : null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton(
                    onPressed:
                        _qty > 1 ? () => setState(() => _qty--) : null,
                    icon: const Icon(LucideIcons.circleMinus),
                  ),
                  Text('$_qty', style: AppTextStyles.headlineSmall),
                  IconButton(
                    onPressed: () => setState(() => _qty++),
                    icon: const Icon(LucideIcons.circlePlus,
                        color: AppColors.primary),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _note,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nota (opcional)',
                  hintText: 'Ej: sin hielo...',
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _isLiquor,
                onChanged: (v) => setState(() => _isLiquor = v),
                activeColor: AppColors.statusPurple,
                title: Text('Es licor (botella)', style: AppTextStyles.bodyMedium),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _saveToCatalog,
                      icon: const Icon(LucideIcons.bookmarkPlus, size: 18),
                      label: const Text('Guardar'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _add,
                      icon: const Icon(LucideIcons.plus),
                      label: const Text('Agregar'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Banner modificador rápido al pie ──────────────────────────────────────────

class _QuickNotesBanner extends StatelessWidget {
  const _QuickNotesBanner({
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
                  style: _sheetText(12, FontWeight.w800, AppColors.primary,
                      height: 1.33),
                ),
              ),
              InkWell(
                onTap: onClose,
                child: const Icon(LucideIcons.x,
                    size: 16, color: AppColors.primary),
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
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: scheme.surface,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(note,
                            style: _sheetText(
                                11, FontWeight.w700, AppColors.primary,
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

// ── Hoja modal de notas rápidas y personalizadas ───────────────────────────────

class _QuickNoteSheet extends StatefulWidget {
  const _QuickNoteSheet({
    required this.product,
    required this.onAdd,
  });

  final ProductEntity product;
  final void Function(int qty, String? note) onAdd;

  @override
  State<_QuickNoteSheet> createState() => _QuickNoteSheetState();
}

class _QuickNoteSheetState extends State<_QuickNoteSheet> {
  final _noteCtrl = TextEditingController();
  final _selectedNotes = <String>{};
  int _qty = 1;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final parts = <String>[..._selectedNotes];
    final custom = _noteCtrl.text.trim();
    if (custom.isNotEmpty && !parts.contains(custom)) {
      parts.add(custom);
    }
    final combined = parts.isEmpty ? null : parts.join(', ');
    widget.onAdd(_qty, combined);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;

    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppDimensions.radiusXl),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkOutline : AppColors.lightOutline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.product.name,
                          style: AppTextStyles.headlineSmall),
                      Text(
                        '${widget.product.price.toCop}  ·  Personalizar',
                        style: AppTextStyles.labelMedium
                            .copyWith(color: AppColors.primary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(LucideIcons.x),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Selector de cantidad
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Cantidad', style: AppTextStyles.titleMedium),
                Row(
                  children: [
                    IconButton(
                      onPressed: _qty > 1 ? () => setState(() => _qty--) : null,
                      icon: const Icon(LucideIcons.circleMinus),
                    ),
                    Text('$_qty', style: AppTextStyles.headlineSmall),
                    IconButton(
                      onPressed: () => setState(() => _qty++),
                      icon: const Icon(LucideIcons.circlePlus,
                          color: AppColors.primary),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Chips táctiles de selección rápida
            if (widget.product.defaultNotes.isNotEmpty) ...[
              Text(
                'MODIFICADORES RÁPIDOS',
                style: AppTextStyles.statusBadge.copyWith(color: AppColors.primary),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final note in widget.product.defaultNotes)
                    FilterChip(
                      label: Text(note, style: AppTextStyles.labelSmall),
                      selected: _selectedNotes.contains(note),
                      onSelected: (sel) {
                        setState(() {
                          if (sel) {
                            _selectedNotes.add(note);
                          } else {
                            _selectedNotes.remove(note);
                          }
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: 14),
            ],

            // Campo de nota libre personalizada
            Text(
              'NOTA PERSONALIZADA (OPCIONAL)',
              style: AppTextStyles.statusBadge.copyWith(color: AppColors.primary),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _noteCtrl,
              textCapitalization: TextCapitalization.sentences,
              maxLines: 2,
              minLines: 1,
              decoration: const InputDecoration(
                hintText: 'Ej: sin cebolla, término medio, vaso con hielo...',
                prefixIcon: Icon(LucideIcons.squarePen),
              ),
            ),
            const SizedBox(height: 18),

            FilledButton.icon(
              onPressed: _submit,
              icon: const Icon(LucideIcons.check),
              label: Text(
                _selectedNotes.isEmpty && _noteCtrl.text.trim().isEmpty
                    ? 'Agregar sin notas ($_qty)'
                    : 'Agregar con nota ($_qty)',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

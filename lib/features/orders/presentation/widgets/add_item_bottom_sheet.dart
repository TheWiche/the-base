import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/settings/bar_settings_provider.dart';
import '../../../../core/settings/category_icon_provider.dart';
import '../../../../core/settings/category_order_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/pwa_sheet.dart';
import '../../../bar_link/domain/sold_out.dart';
import '../../../bar_link/presentation/providers/bar_link_provider.dart';
import '../../../bar_link/presentation/widgets/sold_out_dialog.dart';
import '../../../products/domain/entities/product_entity.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../domain/entities/order_item_entity.dart';
import '../providers/order_providers.dart';
import 'add_item_cart_bar.dart';
import 'add_item_category_strip.dart';
import 'add_item_product_grid.dart';
import 'add_item_style.dart';
import 'add_item_sub_sheets.dart';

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
  ConsumerState<AddItemBottomSheet> createState() => _AddItemBottomSheetState();
}

class _AddItemBottomSheetState extends ConsumerState<AddItemBottomSheet> {
  final _srchCtrl = TextEditingController();
  final _listCtrl = ScrollController();
  final _stripCtrl = ScrollController();
  final Map<String, GlobalKey> _chipKeys = {};
  int _dir = 0; // dirección del último cambio de categoría (-1, 0, 1)
  Offset? _touchStart;

  /// false = carrusel horizontal · true = todas las categorías a la vista.
  bool _catsExpanded = false;
  static const _catsExpandedKey = 'bonanza_add_item_cats_expanded';

  String? _selectedMenuCat; // se auto-selecciona la primera al cargar
  String? _selectedSubcat;
  String _searchQuery = '';
  bool _isSubmitting = false;
  final _cart = <CartEntry>[];
  ProductEntity? _lastAddedProduct;

  @override
  void initState() {
    super.initState();
    // Lectura síncrona: el modo recordado se ve desde el primer cuadro.
    _catsExpanded = ref.read(sharedPreferencesProvider).getBool(_catsExpandedKey) ?? false;
  }

  void _toggleCatsExpanded() {
    final next = !_catsExpanded;
    setState(() => _catsExpanded = next);
    ref.read(sharedPreferencesProvider).setBool(_catsExpandedKey, next);
  }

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
        _cart.add(CartEntry(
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

  void _changeCartQty(CartEntry entry, int delta) {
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

  void _setCartNote(CartEntry entry, String? note) {
    setState(() {
      final clean = (note == null || note.trim().isEmpty) ? null : note.trim();
      entry.note = clean;
    });
  }

  void _submitCart(bool? toBar) {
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
        toBar: toBar,
      ));
    }
    Navigator.of(context).pop();
  }

  // ── Product pick ──────────────────────────────────────────────────────────

  /// Lo que la barra ya no tiene solo se anota si el mesero dice que ya lo sirvió.
  Future<bool> _confirmIfSoldOut(String name) async {
    if (!isSoldOut(name, ref.read(barLinkProvider).soldOut)) return true;
    return await askSoldOut(context, name) && mounted;
  }

  Future<void> _unlessSoldOut(ProductEntity p, void Function(ProductEntity) add) async {
    if (await _confirmIfSoldOut(p.name)) add(p);
  }

  void _pickProduct(ProductEntity p) {
    if (!p.isAvailable) return;
    if (p.isComposable && p.baseCategories.isNotEmpty) {
      _pickComposableBase(p);
      return;
    }
    _addToCart(p.name, p.price, p.isLiquor ? ProductCategory.liquor : ProductCategory.standard,
        menuCategory: p.category, subcategory: p.subcategory);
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
    showPwaSheet<void>(
      context: context,
      builder: (_) => QuickNoteContent(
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
          item.note = (item.note == null || item.note!.isEmpty) ? note : '${item.note}, $note';
        }
      }
      _lastAddedProduct = null;
    });
    AppToast.success(context, 'Nota aplicada: "$note"');
  }

  /// Selector de base para un producto combinable (ej. Michelada → cerveza/soda).
  void _pickComposableBase(ProductEntity p) {
    final all = ref.read(productsProvider).valueOrNull ?? [];
    showPwaSheet<void>(
      context: context,
      builder: (_) => ComposableBaseContent(
        product: p,
        available: all.where((x) => x.isAvailable).toList(),
        soldOut: ref.read(barLinkProvider).soldOut,
        onPick: (opt, baseCat, note) async {
          if (!await _confirmIfSoldOut(opt.name)) return false;
          _addToCart(
            composedName(p.name, opt.name),
            p.price,
            ProductCategory.standard,
            note: note,
            menuCategory: p.category,
            subcategory: baseCat,
          );
          return true;
        },
      ),
    );
  }

  // ── Custom item ("¿Algo fuera del menú?") ─────────────────────────────────

  void _openCustomForm() {
    showPwaSheet<void>(
      context: context,
      builder: (_) => CustomItemContent(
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
    showPwaSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          void refresh() {
            setSheetState(() {});
            setState(() {});
          }

          return Consumer(
            builder: (_, ref, __) {
              final link = ref.watch(barLinkProvider);
              return CartReviewContent(
                cart: _cart,
                count: _cartCount,
                total: _cartTotal,
                submitting: _isSubmitting,
                linkedToBar: link.isLinked,
                soldOut: link.soldOut,
                onChangeQty: (e, delta) {
                  _changeCartQty(e, delta);
                  refresh();
                },
                onEditNote: (e) async {
                  final note = await _promptNote(e);
                  if (note != null) {
                    _setCartNote(e, note.isEmpty ? null : note);
                    refresh();
                  }
                },
                onSubmit: (toBar) {
                  Navigator.of(ctx).pop();
                  _submitCart(toBar);
                },
              );
            },
          );
        },
      ),
    ).then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<String?> _promptNote(CartEntry entry) {
    return showPwaSheet<String>(
      context: context,
      builder: (_) => EditCartNoteContent(name: entry.name, initial: entry.note ?? ''),
    );
  }

  // ── Navegación entre categorías ───────────────────────────────────────────

  void _selectCategory(String cat, List<String> categories) {
    final from = _selectedMenuCat == null ? -1 : categories.indexOf(_selectedMenuCat!);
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
      final ctx =
          (centerCat == null || _catsExpanded) ? null : _chipKeys[centerCat]?.currentContext;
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
    final soldOut = ref.watch(barLinkProvider.select((s) => s.soldOut));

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
            .where((p) => p.category == _selectedMenuCat && p.subcategory != null)
            .map((p) => p.subcategory!)
            .toSet()
            .toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())));

    final uniformPrice = shown.length > 1 && shown.every((p) => p.price == shown.first.price)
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
    final categoryTotal = _selectedMenuCat == null ? 0 : (catCounts[_selectedMenuCat!] ?? 0);
    final cartByCat = <String, int>{};
    for (final e in _cart) {
      final c = e.menuCategory;
      if (c != null) cartByCat[c] = (cartByCat[c] ?? 0) + e.quantity;
    }
    final gridKey = searching ? 'q:$_searchQuery' : '$_selectedMenuCat|${_selectedSubcat ?? ''}';

    final mq = MediaQuery.of(context);
    final keyboard = mq.viewInsets.bottom;
    final height = (mq.size.height * 0.92).clamp(0.0, mq.size.height - mq.padding.top - keyboard);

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
                    child: const Icon(LucideIcons.shoppingBag, color: AppColors.primary, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Agregar a la Mesa',
                            style: addItemSheetText(18, FontWeight.w700, scheme.onSurface,
                                height: 1.4)),
                        Text(
                          session == null ? barName : '${session.inline}  ·  $barName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              addItemSheetText(13, FontWeight.w700, AppColors.primary, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(LucideIcons.x, size: 20, color: scheme.onSurface),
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
                  color: addItemCardColor(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: scheme.outline),
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.search, size: 18, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _srchCtrl,
                        style: addItemSheetText(14, FontWeight.w600, scheme.onSurface),
                        cursorColor: AppColors.primary,
                        decoration: InputDecoration(
                          isCollapsed: true,
                          contentPadding: EdgeInsets.zero,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          hintText: 'Buscar producto...',
                          hintStyle: addItemSheetText(
                              14, FontWeight.w600, scheme.onSurfaceVariant.withValues(alpha: 0.6)),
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
                          child: Icon(LucideIcons.x, size: 16, color: scheme.onSurface),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // ── Tira de categorías ──────────────────────────────────
            if (categories.isNotEmpty)
              AddItemCategoryStrip(
                controller: _stripCtrl,
                categories: categories,
                selected: _selectedMenuCat,
                searching: searching,
                catCounts: catCounts,
                cartByCat: cartByCat,
                icons: icons,
                chipKeys: _chipKeys,
                expanded: _catsExpanded,
                onToggleExpanded: _toggleCatsExpanded,
                onSelect: (c) => _selectCategory(c, categories),
              ),

            // ── Barra de filtro / subcategorías ─────────────────────
            AddItemFilterBar(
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
                        child: AddItemProductGrid(
                          shown: shown,
                          cart: _cart,
                          searching: searching,
                          searchQuery: _searchQuery,
                          hasUniformPrice: uniformPrice != null,
                          soldOut: soldOut,
                          onPick: (p) => _unlessSoldOut(p, _pickProduct),
                          onQuickNote: (p) => _unlessSoldOut(p, _openQuickNoteSheet),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    AddItemOutOfMenuCard(onTap: _openCustomForm),
                  ],
                ),
              ),
            ),

            // ── Banner de modificador rápido ────────────────────────
            if (_lastAddedProduct != null && _lastAddedProduct!.defaultNotes.isNotEmpty)
              AddItemQuickNotesBanner(
                product: _lastAddedProduct!,
                onNoteTap: _applyNoteToLastAdded,
                onClose: () => setState(() => _lastAddedProduct = null),
              ),

            // ── Barra del pedido ────────────────────────────────────
            AddItemCartBar(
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

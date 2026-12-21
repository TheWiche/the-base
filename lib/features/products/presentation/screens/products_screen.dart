import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/errors/result.dart';
import '../../../../core/settings/category_icon_provider.dart';
import '../../../../core/settings/category_order_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/pwa_fab.dart';
import '../../../../core/widgets/pwa_page_header.dart';
import '../../../../core/widgets/pwa_sheet.dart';
import '../../domain/entities/product_entity.dart';
import '../providers/product_providers.dart';
import '../widgets/product_card.dart';
import '../widgets/product_editor_sheet.dart';

/// Menú (`ProductsScreen` de la PWA): buscar, filtrar por categoría, marcar
/// agotados y abrir el editor para crear o editar. Los productos persisten
/// entre turnos.
class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  final _searchController = TextEditingController();
  String _search = '';
  String? _selectedCategory; // null = Todas

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _toggle(ProductEntity product) async {
    final toggle = ref.read(toggleAvailabilityUseCaseProvider);
    final result = await toggle.call(product.id);
    if (!mounted) return;
    if (result case Err(:final failure)) {
      AppToast.error(context, failure.message);
      return;
    }
    final nowAvailable = !product.isAvailable;
    AppToast.success(
      context,
      nowAvailable ? '${product.name}: disponible de nuevo' : '${product.name}: marcado agotado',
      actionLabel: 'Deshacer',
      // Alternar es su propia inversa: deshacer vuelve a llamar sobre el mismo id.
      onAction: () async {
        final undo = await toggle.call(product.id);
        if (undo case Err(:final failure) when mounted) {
          AppToast.error(context, failure.message);
        }
      },
    );
  }

  void _openEditor(ProductEntity? existing) {
    final products = ref.read(productsProvider).valueOrNull ?? const <ProductEntity>[];
    showPwaSheet<void>(
      context: context,
      builder: (_) => ProductEditorSheet(existing: existing, allProducts: products),
    );
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(productsProvider);
    final icons = ref.watch(categoryIconsProvider);
    final order = ref.watch(categoryOrderProvider);

    final products = productsAsync.valueOrNull ?? const <ProductEntity>[];
    final present = <String>{for (final p in products) p.category};
    final categories = <String>[
      ...order.where(present.contains),
      ...present.where((c) => !order.contains(c)),
    ];
    final searching = _search.trim().isNotEmpty;
    final shown = products.where((p) {
      if (searching) return p.name.toLowerCase().contains(_search.toLowerCase());
      return _selectedCategory == null || p.category == _selectedCategory;
    }).toList();
    final agotadoCount = products.where((p) => !p.isAvailable).length;

    return Scaffold(
      body: Stack(
        children: [
          Column(
            children: [
              PwaPageHeader(
                title: 'Menú',
                subtitle: 'Crea, edita y marca agotados',
                onBack: () => context.canPop() ? context.pop() : context.go('/'),
                actions: [
                  _CategoriesButton(onTap: () => context.push('/products/categories')),
                ],
              ),
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate([
                          _SearchRow(
                            controller: _searchController,
                            agotadoCount: agotadoCount,
                            onChanged: (v) => setState(() => _search = v),
                            onClear: () {
                              _searchController.clear();
                              setState(() => _search = '');
                            },
                          ),
                          if (!searching) ...[
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                MenuCategoryChip(
                                  label: 'Todas',
                                  icon: LucideIcons.layoutGrid,
                                  selected: _selectedCategory == null,
                                  onTap: () => setState(() => _selectedCategory = null),
                                ),
                                for (final cat in categories)
                                  MenuCategoryChip(
                                    label: cat,
                                    icon: categoryIconFor(icons, cat),
                                    selected: _selectedCategory == cat,
                                    onTap: () => setState(() => _selectedCategory = cat),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 12),
                        ]),
                      ),
                    ),
                    if (productsAsync.isLoading && products.isEmpty)
                      const SliverToBoxAdapter(child: _Loading())
                    else if (productsAsync.hasError && products.isEmpty)
                      SliverToBoxAdapter(
                        child: _Message('Error cargando menú: ${productsAsync.error}'),
                      )
                    else if (shown.isEmpty)
                      const SliverToBoxAdapter(child: _Message('Sin resultados.'))
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                        sliver: SliverGrid(
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            mainAxisExtent: 112,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (_, i) => ProductCard(
                              key: ValueKey(shown[i].id),
                              product: shown[i],
                              onTap: () => _openEditor(shown[i]),
                              onToggle: () => _toggle(shown[i]),
                            ),
                            childCount: shown.length,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          PwaFab(label: 'Producto', onPressed: () => _openEditor(null)),
        ],
      ),
    );
  }
}

class _CategoriesButton extends StatelessWidget {
  const _CategoriesButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.folderKanban, size: 16, color: AppColors.primary),
            SizedBox(width: 6),
            Text(
              'Categorías',
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchRow extends StatelessWidget {
  const _SearchRow({
    required this.controller,
    required this.agotadoCount,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final int agotadoCount;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: dark ? AppColors.darkCard : AppColors.lightCard,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.outline),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.search, size: 18, color: scheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: controller,
                    onChanged: onChanged,
                    cursorColor: AppColors.primary,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      contentPadding: EdgeInsets.zero,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      hintText: 'Buscar en el menú...',
                      hintStyle: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                ),
                if (controller.text.isNotEmpty)
                  InkWell(
                    onTap: onClear,
                    child: Icon(LucideIcons.x, size: 16, color: scheme.onSurface),
                  ),
              ],
            ),
          ),
        ),
        if (agotadoCount > 0) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.statusRed.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '$agotadoCount',
              style: const TextStyle(
                fontFamily: 'Nunito',
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: AppColors.statusRed,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 80),
      child: Center(
        child: SizedBox(
          width: 32,
          height: 32,
          child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.primary),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'Nunito',
          fontSize: 14,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/settings/category_icon_provider.dart';
import '../../../../core/settings/category_order_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/pwa_fab.dart';
import '../../../../core/widgets/pwa_page_header.dart';
import '../../../../core/widgets/pwa_prompts.dart';
import '../../../../core/widgets/pwa_sheet.dart';
import '../providers/product_providers.dart';

/// Categorías (`CategoryManagerScreen` de la PWA): crear, renombrar, eliminar,
/// reordenar con flechas y elegir el ícono. El orden se persiste; renombrar
/// actualiza todos los productos.
class CategoryManagerScreen extends ConsumerWidget {
  const CategoryManagerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order = ref.watch(categoryOrderProvider);
    final products = ref.watch(productsProvider).valueOrNull ?? [];
    final icons = ref.watch(categoryIconsProvider);

    // Categorías = orden guardado + las que existan en productos y falten.
    final fromProducts = <String>{for (final p in products) p.category};
    final categories = <String>[...order, ...fromProducts.where((c) => !order.contains(c))];
    int countIn(String c) => products.where((p) => p.category == c).length;

    return Scaffold(
      body: Stack(
        children: [
          Column(
            children: [
              PwaPageHeader(
                title: 'Categorías',
                onBack: () => context.canPop() ? context.pop() : context.go('/products'),
              ),
              Expanded(
                child: categories.isEmpty
                    ? Center(
                        child: Text(
                          'Sin categorías todavía',
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 15,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                        itemCount: categories.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) => _CategoryRow(
                          name: categories[i],
                          count: countIn(categories[i]),
                          icon: categoryIconFor(icons, categories[i]),
                          canMoveUp: i > 0,
                          canMoveDown: i < categories.length - 1,
                          onMove: (delta) => _move(ref, categories, i, delta),
                          onPickIcon: () => _pickIcon(context, ref, categories[i]),
                          onRename: () => _rename(context, ref, categories[i]),
                          onDelete: () =>
                              _delete(context, ref, categories[i], countIn(categories[i])),
                        ),
                      ),
              ),
            ],
          ),
          PwaFab(label: 'Categoría', onPressed: () => _add(context, ref, categories)),
        ],
      ),
    );
  }

  void _move(WidgetRef ref, List<String> categories, int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= categories.length) return;
    final next = [...categories];
    final item = next.removeAt(index);
    next.insert(target, item);
    ref.read(categoryOrderProvider.notifier).setOrder(next);
  }

  Future<void> _add(BuildContext context, WidgetRef ref, List<String> categories) async {
    final name = await showPwaNamePrompt(
      context: context,
      title: 'Nueva categoría',
      hint: 'Nombre de la categoría',
      confirmLabel: 'Guardar',
    );
    if (name == null || categories.contains(name)) return;
    ref.read(categoryOrderProvider.notifier).setOrder([...categories, name]);
  }

  Future<void> _rename(BuildContext context, WidgetRef ref, String cat) async {
    final name = await showPwaNamePrompt(
      context: context,
      title: 'Renombrar categoría',
      hint: 'Nombre de la categoría',
      confirmLabel: 'Guardar',
      initial: cat,
    );
    if (name == null || name == cat) return;
    await ref.read(productRepositoryProvider).renameCategory(cat, name);
    ref.read(categoryOrderProvider.notifier).rename(cat, name);
    ref.read(categoryIconsProvider.notifier).rename(cat, name);
  }

  void _delete(BuildContext context, WidgetRef ref, String cat, int count) {
    if (count > 0) {
      AppToast.error(
        context,
        'No puedes eliminar "$cat": tiene $count producto${count == 1 ? '' : 's'}. '
        'Cámbiales la categoría primero.',
      );
      return;
    }
    ref.read(categoryOrderProvider.notifier).remove(cat);
  }

  /// Selector de ícono: íconos temáticos del bar en cuatro secciones.
  Future<void> _pickIcon(BuildContext context, WidgetRef ref, String cat) async {
    final current = resolveIconKey(ref.read(categoryIconsProvider)[cat] ?? defaultIconKeyFor(cat));
    final selected = await showPwaSheet<String>(
      context: context,
      builder: (ctx) => _IconPicker(category: cat, currentKey: current),
    );
    if (selected != null) {
      ref.read(categoryIconsProvider.notifier).setIcon(cat, selected);
    }
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.name,
    required this.count,
    required this.icon,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onMove,
    required this.onPickIcon,
    required this.onRename,
    required this.onDelete,
  });

  final String name;
  final int count;
  final IconData icon;
  final bool canMoveUp;
  final bool canMoveDown;
  final void Function(int delta) onMove;
  final VoidCallback onPickIcon;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outline),
      ),
      child: Row(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ArrowButton(
                icon: LucideIcons.arrowUp,
                tooltip: 'Subir',
                enabled: canMoveUp,
                onTap: () => onMove(-1),
              ),
              _ArrowButton(
                icon: LucideIcons.arrowDown,
                tooltip: 'Bajar',
                enabled: canMoveDown,
                onTap: () => onMove(1),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Tooltip(
            message: 'Cambiar ícono',
            child: InkWell(
              onTap: onPickIcon,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 20, color: AppColors.primary),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                Text(
                  '$count producto${count == 1 ? '' : 's'}',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Renombrar',
            onPressed: onRename,
            icon: Icon(LucideIcons.pen, size: 18, color: scheme.onSurface),
          ),
          IconButton(
            tooltip: 'Eliminar',
            onPressed: onDelete,
            icon: const Icon(LucideIcons.trash2, size: 18, color: AppColors.statusRed),
          ),
        ],
      ),
    );
  }
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Opacity(
          opacity: enabled ? 1 : 0.25,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Icon(icon, size: 15, color: Theme.of(context).colorScheme.onSurface),
          ),
        ),
      ),
    );
  }
}

class _IconPicker extends StatelessWidget {
  const _IconPicker({required this.category, required this.currentKey});

  final String category;
  final String currentKey;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
                  'Ícono para "$category"',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 17,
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
          for (final group in kCategoryIconGroups) ...[
            const SizedBox(height: 16),
            Text(
              group.title.toUpperCase(),
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 11,
                fontWeight: FontWeight.w900,
                letterSpacing: 1,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 6,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              children: [
                for (final entry in group.icons.entries)
                  Tooltip(
                    message: entry.value.label,
                    child: InkWell(
                      onTap: () => Navigator.of(context).pop(entry.key),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(
                            alpha: entry.key == currentKey ? 0.2 : 0.06,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: entry.key == currentKey ? AppColors.primary : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        child: Icon(entry.value.icon, size: 22, color: AppColors.primary),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

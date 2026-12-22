import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_base/core/settings/category_icon_provider.dart';
import 'package:the_base/core/theme/theme_provider.dart';
import 'package:the_base/features/products/presentation/providers/product_providers.dart';
import 'package:the_base/features/products/presentation/screens/category_manager_screen.dart';

void main() {
  final options = [for (final g in kCategoryIconGroups) ...g.icons.values];
  final keys = [for (final g in kCategoryIconGroups) ...g.icons.keys];

  test('offers the 73 icons of the PWA in four sections', () {
    expect(kCategoryIconGroups.map((g) => g.title), ['Licores', 'Bebidas', 'Comida', 'Otros']);
    expect(kCategoryIconGroups.map((g) => g.icons.length), [8, 16, 26, 23]);
    expect(keys.length, 73);
    expect(kCategoryIconChoices.length, 73);
  });

  test('never draws the same picture or uses the same name twice', () {
    expect(options.map((o) => o.icon.codePoint).toSet().length, options.length);
    expect(options.map((o) => o.label).toSet().length, options.length);
  });

  test('has no key in two sections', () {
    expect(keys.toSet().length, keys.length);
  });

  test('keeps every key older versions could have saved working', () {
    const legacy = [
      'coctel', 'cerveza', 'vino', 'botella', 'gaseosa', 'agua', 'cafe', 'te', 'frio', //
      'paleta', 'batido', 'fiesta', 'noche', 'comida', 'rapida', 'hamburguesa', 'pizza',
      'postre', 'picada', 'mariscos', 'desayuno', 'destacado', 'promo', 'otros',
    ];
    for (final key in legacy) {
      expect(kCategoryIconChoices[resolveIconKey(key)], isNotNull, reason: key);
    }
    expect(resolveIconKey('te'), 'cafe');
    expect(resolveIconKey('mariscos'), 'plato');
    expect(resolveIconKey('coctel'), 'coctel');
  });

  test('every default icon exists and old assignments resolve', () {
    for (final cat in [
      'Mojitos',
      'Cervezas',
      'Granizados',
      'Gaseosas',
      'Paletas',
      'Vinos',
      'Licores',
      'Aguas',
      'Café',
      'Otra'
    ]) {
      expect(kCategoryIconChoices[defaultIconKeyFor(cat)], isNotNull, reason: cat);
    }
    expect(categoryIconFor(const {'X': 'hoja'}, 'X'), LucideIcons.leaf);
    expect(categoryIconFor(const {'X': 'mariscos'}, 'X'), LucideIcons.utensilsCrossed);
    expect(categoryIconFor(const {'X': 'inexistente'}, 'X'), LucideIcons.layoutGrid);
  });

  testWidgets('the picker lists the four sections and saves the chosen icon', (tester) async {
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        productsProvider.overrideWithValue(const AsyncData([])),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: CategoryManagerScreen()),
      ),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Cambiar ícono').first);
    await tester.pumpAndSettle();

    expect(find.text('LICORES'), findsOneWidget);
    expect(find.text('BEBIDAS'), findsOneWidget);
    expect(find.text('COMIDA'), findsOneWidget);
    expect(find.text('OTROS'), findsOneWidget);

    await tester.tap(find.byTooltip('Hierbabuena'));
    await tester.pumpAndSettle();

    expect(container.read(categoryIconsProvider).values, contains('hoja'));
  });
}

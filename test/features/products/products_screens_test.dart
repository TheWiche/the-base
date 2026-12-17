import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_base/core/errors/result.dart';
import 'package:the_base/core/settings/category_order_provider.dart';
import 'package:the_base/core/theme/theme_provider.dart';
import 'package:the_base/features/products/domain/entities/product_entity.dart';
import 'package:the_base/features/products/domain/repositories/i_product_repository.dart';
import 'package:the_base/features/products/presentation/providers/product_providers.dart';
import 'package:the_base/features/products/presentation/screens/category_manager_screen.dart';
import 'package:the_base/features/products/presentation/screens/products_screen.dart';
import 'package:the_base/features/products/presentation/widgets/product_card.dart';

class _FakeProductRepository implements IProductRepository {
  _FakeProductRepository(this.products);

  final List<ProductEntity> products;
  final toggled = <int>[];
  final added = <Map<String, Object?>>[];
  final deleted = <int>[];

  @override
  Stream<List<ProductEntity>> watchAll() => Stream.value(products);

  @override
  Future<Result<void>> toggleAvailability(int productId) async {
    toggled.add(productId);
    return const Ok(null);
  }

  @override
  Future<Result<int>> addProduct({
    required String name,
    required int price,
    required String category,
    String? subcategory,
    required bool isLiquor,
    bool isComposable = false,
    List<String> baseCategories = const [],
    List<String> defaultNotes = const [],
  }) async {
    added.add({
      'name': name,
      'price': price,
      'category': category,
      'subcategory': subcategory,
      'isLiquor': isLiquor,
      'defaultNotes': defaultNotes,
    });
    return const Ok(99);
  }

  @override
  Future<Result<void>> deleteProduct(int productId) async {
    deleted.add(productId);
    return const Ok(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _aguila = ProductEntity(
  id: 1,
  name: 'Aguila',
  price: 6000,
  category: 'Cervezas',
  isLiquor: false,
  isAvailable: true,
  defaultNotes: ['Bien fría'],
);
const _poker = ProductEntity(
  id: 2,
  name: 'Poker',
  price: 5500,
  category: 'Cervezas',
  isLiquor: false,
  isAvailable: false,
);
const _ron = ProductEntity(
  id: 3,
  name: 'Ron botella',
  price: 90000,
  category: 'Licores',
  isLiquor: true,
  isAvailable: true,
);

void main() {
  late _FakeProductRepository repo;
  late ProviderContainer container;

  void tallScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> drainToast(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  Future<void> pumpApp(
    WidgetTester tester, {
    String location = '/products',
    List<ProductEntity> products = const [_aguila, _poker, _ron],
    List<String>? order,
  }) async {
    tallScreen(tester);
    SharedPreferences.setMockInitialValues({
      if (order != null) 'thebase_category_order': '["${order.join('","')}"]',
    });
    final prefs = await SharedPreferences.getInstance();
    repo = _FakeProductRepository(products);
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        productRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('INICIO'))),
        GoRoute(
          path: '/products',
          builder: (_, __) => const ProductsScreen(),
          routes: [
            GoRoute(path: 'categories', builder: (_, __) => const CategoryManagerScreen()),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  group('ProductsScreen', () {
    testWidgets('shows products, sold-out badge and category chips', (tester) async {
      await pumpApp(tester);

      expect(find.text('Menú'), findsOneWidget);
      expect(find.text('Crea, edita y marca agotados'), findsOneWidget);
      expect(find.text('Aguila'), findsOneWidget);
      expect(find.text('Poker'), findsOneWidget);
      expect(find.text('Ron botella'), findsOneWidget);
      expect(find.text('DISPONIBLE'), findsNWidgets(2));
      expect(find.text('AGOTADO'), findsOneWidget);
      // contador de agotados junto al buscador
      expect(find.text('1'), findsWidgets);
      expect(find.text('Todas'), findsOneWidget);
      expect(find.text('Cervezas'), findsOneWidget);
      expect(find.text('Licores'), findsOneWidget);
    });

    testWidgets('category chip filters the grid', (tester) async {
      await pumpApp(tester);

      await tester.tap(find.text('Licores'));
      await tester.pump();

      expect(find.text('Ron botella'), findsOneWidget);
      expect(find.text('Aguila'), findsNothing);
    });

    testWidgets('search filters by name and hides the chips', (tester) async {
      await pumpApp(tester);

      await tester.enterText(find.byType(TextField).first, 'pok');
      await tester.pump();

      expect(find.text('Poker'), findsOneWidget);
      expect(find.text('Aguila'), findsNothing);
      expect(find.text('Todas'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'zzz');
      await tester.pump();
      expect(find.text('Sin resultados.'), findsOneWidget);
    });

    testWidgets('switch toggles availability and toast offers undo', (tester) async {
      await pumpApp(tester);

      await tester.tap(
        find.descendant(
          of: find.ancestor(of: find.text('Aguila'), matching: find.byType(ProductCard)),
          matching: find.byType(AvailabilitySwitch),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(repo.toggled, [1]);
      expect(find.text('Aguila: marcado agotado'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text('DESHACER'));
      await tester.pump();
      await tester.pump();
      expect(repo.toggled, [1, 1]);
      await drainToast(tester);
    });

    testWidgets('Producto button opens the editor and validates name and price', (tester) async {
      await pumpApp(tester);

      await tester.tap(find.text('Producto'));
      await tester.pumpAndSettle();
      expect(find.text('Nuevo producto'), findsOneWidget);

      await tester.tap(find.text('Crear producto'));
      await tester.pump();
      expect(find.text('Ingresa nombre y precio válidos.'), findsOneWidget);
      expect(repo.added, isEmpty);
      await drainToast(tester);
    });

    testWidgets('editor creates a product with the chosen category', (tester) async {
      await pumpApp(tester);

      await tester.tap(find.text('Producto'));
      await tester.pumpAndSettle();

      final fields =
          find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField));
      await tester.enterText(fields.at(0), 'Club Colombia');
      await tester.enterText(fields.at(1), '7000');
      await tester
          .tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('Cervezas')));
      await tester.pump();
      await tester.tap(find.text('Crear producto'));
      await tester.pumpAndSettle();

      expect(repo.added, hasLength(1));
      expect(repo.added.single['name'], 'Club Colombia');
      expect(repo.added.single['price'], 7000);
      expect(repo.added.single['category'], 'Cervezas');
      expect(find.text('Nuevo producto'), findsNothing);
    });

    testWidgets('editor asks for a category before saving', (tester) async {
      await pumpApp(tester);

      await tester.tap(find.text('Producto'));
      await tester.pumpAndSettle();
      final fields =
          find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField));
      await tester.enterText(fields.at(0), 'Nuevo');
      await tester.enterText(fields.at(1), '1000');
      await tester.tap(find.text('Crear producto'));
      await tester.pump();

      expect(find.text('Elige o crea una categoría.'), findsOneWidget);
      expect(repo.added, isEmpty);
      await drainToast(tester);
    });

    testWidgets('editing an existing product offers delete with confirmation', (tester) async {
      await pumpApp(tester);

      await tester.tap(find.text('Ron botella'));
      await tester.pumpAndSettle();
      expect(find.text('Editar producto'), findsOneWidget);

      await tester.tap(find.text('Eliminar producto'));
      await tester.pumpAndSettle();
      expect(find.text('¿Eliminar "Ron botella" del menú?'), findsOneWidget);

      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();

      expect(repo.deleted, [3]);
      expect(find.text('Editar producto'), findsNothing);
    });
  });

  group('CategoryManagerScreen', () {
    testWidgets('lists categories with product counts', (tester) async {
      await pumpApp(tester, location: '/products/categories', order: ['Cervezas', 'Licores']);

      expect(find.text('Categorías'), findsOneWidget);
      expect(find.text('Cervezas'), findsOneWidget);
      expect(find.text('2 productos'), findsOneWidget);
      expect(find.text('1 producto'), findsOneWidget);
    });

    testWidgets('down arrow moves a category and persists the order', (tester) async {
      await pumpApp(tester, location: '/products/categories', order: ['Cervezas', 'Licores']);

      await tester.tap(find.byTooltip('Bajar').first);
      await tester.pump();

      expect(container.read(categoryOrderProvider), ['Licores', 'Cervezas']);
    });

    testWidgets('cannot delete a category that still has products', (tester) async {
      await pumpApp(tester, location: '/products/categories', order: ['Cervezas', 'Licores']);

      await tester.tap(find.byTooltip('Eliminar').first);
      await tester.pump();

      expect(find.textContaining('No puedes eliminar "Cervezas"'), findsOneWidget);
      expect(container.read(categoryOrderProvider), contains('Cervezas'));
      await drainToast(tester);
    });

    testWidgets('an empty category can be deleted', (tester) async {
      await pumpApp(
        tester,
        location: '/products/categories',
        order: ['Cervezas', 'Licores', 'Vacia'],
      );

      await tester.tap(find.byTooltip('Eliminar').last);
      await tester.pump();

      expect(container.read(categoryOrderProvider), ['Cervezas', 'Licores']);
    });

    testWidgets('Categoría button adds a new category', (tester) async {
      await pumpApp(tester, location: '/products/categories', order: ['Cervezas', 'Licores']);

      await tester.tap(find.text('Categoría'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Cocteles');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      expect(container.read(categoryOrderProvider), ['Cervezas', 'Licores', 'Cocteles']);
    });
  });
}

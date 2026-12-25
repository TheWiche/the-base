import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_base/core/settings/bar_settings_provider.dart';
import 'package:the_base/core/settings/financial_settings_provider.dart';
import 'package:the_base/core/theme/theme_provider.dart';
import 'package:the_base/core/utils/pwa_formatters.dart';
import 'package:the_base/features/settings/presentation/providers/app_info_provider.dart';
import 'package:the_base/features/settings/presentation/screens/settings_screen.dart';

Future<ProviderContainer> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({'thebase_bar_name': 'EL RINCON'});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      appInfoProvider.overrideWith(
        (ref) async => PackageInfo(
          appName: 'The Base',
          packageName: 'the_base',
          version: '1.15.1',
          buildNumber: '31',
        ),
      ),
    ],
  );
  addTearDown(container.dispose);

  final router = GoRouter(
    routes: [GoRoute(path: '/', builder: (_, __) => const SettingsScreen())],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _drainToast(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

void main() {
  group('formatters', () {
    test('formatThousandsDots groups digits and strips the rest', () {
      expect(formatThousandsDots('1500'), '1.500');
      expect(formatThousandsDots('1.234.567'), '1.234.567');
      expect(formatThousandsDots('a12b'), '12');
      expect(formatThousandsDots(''), '');
    });

    test('parseDigits reads only digits', () {
      expect(parseDigits('1.500'), 1500);
      expect(parseDigits(''), 0);
    });
  });

  group('SettingsScreen', () {
    testWidgets('shows bar, amounts and the real app version', (tester) async {
      await _pump(tester);

      expect(find.text('EL RINCON'), findsOneWidget);
      expect(find.text('ESTABLECIMIENTO'), findsOneWidget);
      expect(find.text('BASE Y TURNO'), findsOneWidget);
      expect(find.text('ACERCA DE LA APP'), findsOneWidget);
      expect(find.text('v1.15.1'), findsOneWidget);
      expect(find.text('31'), findsOneWidget);
      expect(find.text('The Base · v1.15.1 · Funciona sin conexión'), findsOneWidget);
    });

    testWidgets('theme toggle persists the chosen mode', (tester) async {
      final container = await _pump(tester);

      await tester.tap(find.text('Oscuro'));
      await tester.pumpAndSettle();

      expect(container.read(themeModeProvider), ThemeMode.dark);
    });

    testWidgets('editing the bar name saves it', (tester) async {
      final container = await _pump(tester);

      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'LA ESQUINA');
      await tester.tap(find.text('Guardar'));
      await tester.pump(const Duration(milliseconds: 600));

      expect(container.read(barNameProvider), 'LA ESQUINA');
      expect(find.text('Nombre del bar actualizado'), findsNothing);
      await _drainToast(tester);
    });

    testWidgets('empty bar name is rejected', (tester) async {
      final container = await _pump(tester);

      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '   ');
      await tester.tap(find.text('Guardar'));
      await tester.pump(const Duration(milliseconds: 600));

      expect(container.read(barNameProvider), 'EL RINCON');
      expect(
        find.text('El nombre del establecimiento no puede estar vacío'),
        findsOneWidget,
      );
      await _drainToast(tester);
    });

    testWidgets('base amount dialog formats thousands and saves', (tester) async {
      final container = await _pump(tester);

      await tester.tap(find.text('Base inicial del turno'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '250000');
      await tester.pump();
      expect(find.text('250.000'), findsOneWidget);

      await tester.tap(find.text('Guardar'));
      await tester.pump(const Duration(milliseconds: 600));

      expect(container.read(financialSettingsProvider).baseAmount, 250000);
      expect(find.text('Base inicial predeterminada actualizada'), findsNothing);
      await _drainToast(tester);
    });

    testWidgets('amounts below 1.000 are rejected', (tester) async {
      final container = await _pump(tester);
      final before = container.read(financialSettingsProvider).incrementStep;

      await tester.tap(find.text('Paso de incremento / reducción'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '500');
      await tester.tap(find.text('Guardar'));
      await tester.pump(const Duration(milliseconds: 600));

      expect(container.read(financialSettingsProvider).incrementStep, before);
      expect(find.text('Ingresa un monto mínimo de \$ 1.000'), findsOneWidget);
      await _drainToast(tester);
    });

    testWidgets('purge button opens the confirmation dialog', (tester) async {
      await _pump(tester);

      await tester.tap(find.text('Purgar historial y caché de pruebas'));
      await tester.pumpAndSettle();

      expect(find.text('¿Purgar historial y datos operativos?'), findsOneWidget);
      expect(find.text('Restaurar catálogo de productos de fábrica'), findsOneWidget);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('¿Purgar historial y datos operativos?'), findsNothing);
    });
  });
}

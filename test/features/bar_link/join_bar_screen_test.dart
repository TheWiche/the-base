import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_base/core/router/app_router.dart';
import 'package:the_base/core/theme/theme_provider.dart';
import 'package:the_base/features/bar_link/data/bar_socket.dart';
import 'package:the_base/features/bar_link/domain/bar_snapshot.dart';
import 'package:the_base/features/bar_link/presentation/providers/bar_link_provider.dart';

const _site = 'https://the-base-pwa.pages.dev/unirse';

/// Uses the real router with the links exactly as Android hands them over.
void main() {
  late SharedPreferences prefs;
  final asked = <(String?, String)>[];

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    asked.clear();
  });

  List<Override> overrides() => [
        sharedPreferencesProvider.overrideWithValue(prefs),
        waiterCheckerProvider.overrideWithValue((code, id, name) async {
          asked.add((code, name));
          return WaiterCheck.ok;
        }),
        barSnapshotSourceProvider.overrideWithValue(() => const Stream<BarSnapshot>.empty()),
      ];

  Future<void> openFrom(WidgetTester tester, String link) async {
    tester.platformDispatcher.defaultRouteNameTestValue = link;
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(),
        child: Consumer(
          builder: (_, ref, __) => MaterialApp.router(routerConfig: ref.watch(appRouterProvider)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The app was already open when the link was touched.
  Future<void> openAnother(WidgetTester tester, String link) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.navigation.name,
      const JSONMethodCodec().encodeMethodCall(
        MethodCall('pushRouteInformation', {'location': link}),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
  }

  Future<void> connect(WidgetTester tester, [String? name]) async {
    if (name != null) await tester.enterText(find.byType(TextField), name);
    await tester.tap(find.text('Conectar'));
    await tester.pumpAndSettle();
  }

  testWidgets('an invitation only asks for the name and a touch', (tester) async {
    await openFrom(tester, '$_site#K7QM-4XPA');
    expect(find.text('Conéctate a la barra'), findsOneWidget);
    await connect(tester, 'Karla');
    expect(asked, [('K7QM4XPA', 'Karla')]);
    expect(find.text('Ya estás conectado'), findsOneWidget);

    // The bar stopped using the code: this phone is already in.
    await openAnother(tester, _site);
    expect(find.text('Ya estás conectado'), findsOneWidget);

    // With another code, from the "Abrir en la app" button, it asks again and keeps the name.
    await openAnother(tester, '$_site?c=ABCDEFGH');
    expect(find.text('Conéctate a la barra'), findsOneWidget);
    await connect(tester);
    expect(asked.last, ('ABCDEFGH', 'Karla'));
    expect(find.text('Ya estás conectado'), findsOneWidget);
  });

  testWidgets('without a code, or with half of one, it asks the register to come in',
      (tester) async {
    for (final link in [_site, '$_site#K7']) {
      await openFrom(tester, link);
      expect(find.text('Conéctate a la barra'), findsOneWidget, reason: link);
      expect(find.byType(TextField), findsOneWidget, reason: link);
    }
    await connect(tester, 'Karla');
    expect(asked, [(null, 'Karla')]);
  });
}

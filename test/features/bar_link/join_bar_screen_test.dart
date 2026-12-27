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
import 'package:the_base/features/bar_link/presentation/widgets/bar_link_section.dart';

const _site = 'https://the-base-pwa.pages.dev/unirse';

/// Uses the real router with the links exactly as Android hands them over.
void main() {
  late SharedPreferences prefs;
  final asked = <(String, String)>[];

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

  testWidgets('an invitation only asks for the name and a touch', (tester) async {
    await openFrom(tester, '$_site#K7QM-4XPA');
    expect(find.text('Conéctate a la barra'), findsOneWidget);
    expect(find.text('Código K7QM-4XPA'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Karla');
    await tester.tap(find.text('Conectar'));
    await tester.pumpAndSettle();
    expect(asked, [('K7QM4XPA', 'Karla')]);
    expect(find.text('Ya estás conectado'), findsOneWidget);
    expect(find.textContaining('como Karla'), findsOneWidget);

    // Another bar, from the "Abrir en la app" button: it warns and keeps the name.
    await openAnother(tester, '$_site?c=ABCDEFGH');
    expect(find.text('Código ABCD-EFGH'), findsOneWidget);
    expect(find.textContaining('Ahora estás en otra barra (K7QM-4XPA)'), findsOneWidget);
    await tester.tap(find.text('Conectar'));
    await tester.pumpAndSettle();
    expect(asked.last, ('ABCDEFGH', 'Karla'));
    expect(find.text('Ya estás conectado'), findsOneWidget);
  });

  testWidgets('an incomplete link lets the waiter paste the code', (tester) async {
    await openFrom(tester, '$_site#K7');
    expect(find.text('Este enlace no sirve'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('settings accept the whole invitation pasted', (tester) async {
    var copied = 'cualquier cosa';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData' ? {'text': copied} : null,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(),
        child: const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: BarLinkSection())),
        ),
      ),
    );
    await tester.tap(find.text('Conectar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pegar'));
    await tester.pumpAndSettle();
    expect(find.text('Lo que copiaste no es un código de la barra.'), findsOneWidget);

    copied = 'Conéctate a la pantalla de la barra en The Base:\n$_site#K7QM-4XPA';
    await tester.tap(find.text('Pegar'));
    await tester.pumpAndSettle();
    expect(find.text('K7QM-4XPA'), findsOneWidget);
    // The same with the keyboard's own paste.
    await tester.enterText(find.byType(TextField).last, '$_site#ABCD-EFGH');
    expect(find.text('ABCD-EFGH'), findsOneWidget);
  });
}

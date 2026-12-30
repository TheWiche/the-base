import 'dart:async';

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
import 'package:the_base/features/bar_link/presentation/widgets/bar_link_status.dart';
import 'package:the_base/features/bar_link/presentation/widgets/bar_link_sync.dart';
import 'package:the_base/features/bar_link/presentation/widgets/sold_out_dialog.dart';
import 'package:the_base/features/orders/domain/entities/order_item_entity.dart';
import 'package:the_base/features/orders/domain/entities/pending_radar_item.dart';
import 'package:the_base/features/orders/presentation/providers/order_providers.dart';
import 'package:the_base/features/orders/presentation/widgets/add_item_sub_sheets.dart';
import 'package:the_base/features/orders/presentation/widgets/table_order_sheets.dart';
import 'package:the_base/features/radar/presentation/providers/radar_providers.dart';
import 'package:the_base/features/radar/presentation/screens/radar_screen.dart';

const _config = BarLinkConfig(code: 'K7QM4XPA', name: 'Camilo', deviceId: 'x');

/// Shows whatever state the test wants, without any connection.
class _FakeLink extends BarLinkNotifier {
  _FakeLink(this.initial);

  final BarLinkState initial;
  final fakeNotices = StreamController<BarNotice>.broadcast();
  int answered = 0;

  @override
  BarLinkState build() => initial;
  @override
  Stream<BarNotice> get notices => fakeNotices.stream;
  @override
  void start() {}
  @override
  void wake() {}
  @override
  void answerCall() {
    answered++;
    state = state.copyWith(calledAt: () => null);
  }

  void show(BarLinkState next) => state = next;
}

void main() {
  late SharedPreferences prefs;
  final channelCalls = <String>[];

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    channelCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async {
        final args = call.arguments;
        channelCalls.add('${call.method} ${args is Map ? args['title'] ?? args['id'] : args}');
        return null;
      },
    );
  });

  Future<void> pump(WidgetTester tester, Widget child, List<Override> overrides) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs), ...overrides],
        child: MaterialApp(home: child),
      ),
    );
    await tester.pump();
  }

  test('the status line says whether the bar sees the orders', () {
    String? text(BarLinkState s) => barLinkStatusText(s);
    const linked = BarLinkState(config: _config);
    expect(text(const BarLinkState()), isNull);
    expect(text(const BarLinkState(refused: true)), contains('La caja no te dejó entrar'));
    expect(text(linked), 'Conectando con la barra…');
    expect(text(linked.copyWith(connection: BarConnection.offline)), 'Sin conexión con la barra');
    expect(
      text(linked.copyWith(connection: BarConnection.offline, unsent: 2)),
      'Sin conexión: la barra no ha visto 2 cambios. Pídelo de palabra.',
    );
    final online = linked.copyWith(connection: BarConnection.online);
    expect(text(online), 'La pantalla de la barra está apagada');
    expect(text(online.copyWith(screens: 1)), 'La barra ve tus pedidos');
    // What the bar has not seen while it does not let the phone in is not "being sent".
    expect(
      text(online.copyWith(screens: 1, waiting: true, unsent: 2)),
      'Falta que te acepten en la caja. Mientras tanto, pide de palabra.',
    );
  });

  testWidgets('settings connect the phone with only a name and explain every problem',
      (tester) async {
    var answer = WaiterCheck.unreachable;
    final asked = <(String?, String)>[];
    await pump(
      tester,
      const Scaffold(body: SingleChildScrollView(child: BarLinkSection())),
      [
        waiterCheckerProvider.overrideWithValue((code, id, name) async {
          asked.add((code, name));
          return answer;
        }),
        barSnapshotSourceProvider.overrideWithValue(() => const Stream<BarSnapshot>.empty()),
      ],
    );
    await tester.tap(find.text('Conectar'));
    await tester.pumpAndSettle();

    Finder confirm() => find.widgetWithText(FilledButton, 'Conectar').last;
    Future<void> tryIt() async {
      await tester.tap(confirm());
      await tester.pumpAndSettle();
    }

    await tryIt();
    expect(find.text('Escribe tu nombre: es lo que verá la barra.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Camilo');
    await tryIt();
    expect(find.textContaining('No se pudo conectar'), findsOneWidget);
    answer = WaiterCheck.notReady;
    await tryIt();
    expect(find.textContaining('La barra todavía no tiene contraseña'), findsOneWidget);
    answer = WaiterCheck.nameTaken;
    await tryIt();
    expect(find.textContaining('Ya hay otro Camilo en la barra'), findsOneWidget);
    answer = WaiterCheck.ok;
    await tryIt();
    expect(asked.last, (null, 'Camilo'));
    expect(find.text('Conectado como Camilo'), findsOneWidget);
    expect(find.text('Sin conexión'), findsOneWidget);

    await tester.tap(find.text('Desconectar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Desconectar'));
    await tester.pumpAndSettle();
    expect(find.text('Enviar mis pedidos a la barra'), findsOneWidget);
  });

  testWidgets('settings say that somebody has to accept the phone, or that it was refused',
      (tester) async {
    final link = _FakeLink(
      const BarLinkState(config: _config, connection: BarConnection.online, waiting: true),
    );
    await pump(tester, const Scaffold(body: SingleChildScrollView(child: BarLinkSection())), [
      barLinkProvider.overrideWith(() => link),
    ]);
    expect(find.text('Pediste entrar como Camilo'), findsOneWidget);
    expect(find.text('Falta que te acepten en la caja'), findsOneWidget);
    link.show(link.initial.copyWith(waiting: false));
    await tester.pump();
    expect(find.text('Conectado como Camilo'), findsOneWidget);
    expect(find.text('En línea'), findsOneWidget);
    link.show(const BarLinkState(refused: true));
    await tester.pump();
    expect(find.textContaining('Puedes pedirlo otra vez.'), findsOneWidget);
    expect(find.text('Ya no uso la barra'), findsOneWidget);
    expect(find.text('Conectar'), findsOneWidget);
    await link.fakeNotices.close();
  });

  testWidgets('tells the waiter that the register accepted, or why the bar sees nothing',
      (tester) async {
    final link = _FakeLink(
      const BarLinkState(config: _config, connection: BarConnection.online, waiting: true),
    );
    // Any screen that does not read the database.
    tester.platformDispatcher.defaultRouteNameTestValue = 'https://the-base-pwa.pages.dev/unirse';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          barLinkProvider.overrideWith(() => link),
        ],
        child: Consumer(
          builder: (_, ref, __) => MaterialApp.router(
            routerConfig: ref.watch(appRouterProvider),
            builder: (_, child) => BarLinkSync(child: child!),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    link.show(link.initial.copyWith(unsent: 1));
    await tester.pump(const Duration(seconds: 11));
    await tester.pump();
    expect(
      find.text('Falta que te acepten en la caja: la barra no ha visto tu último pedido. '
          'Pídelo de palabra.'),
      findsOneWidget,
    );
    link.show(link.initial.copyWith(waiting: false));
    link.fakeNotices.add(const BarAcceptedNotice());
    await tester.pump();
    await tester.pump();
    expect(find.text('La caja te aceptó: ya le llegan tus pedidos.'), findsOneWidget);
    expect(channelCalls, contains('show La caja te aceptó'));
    await tester.pump(const Duration(seconds: 10));
    await link.fakeNotices.close();
  });

  testWidgets('the bar calls: dialog and notification until the waiter answers', (tester) async {
    final link = _FakeLink(const BarLinkState(config: _config));
    await pump(tester, const BarLinkSync(child: Scaffold()), [
      barLinkProvider.overrideWith(() => link),
    ]);
    link.show(link.initial.copyWith(calledAt: () => 5));
    link.fakeNotices.add(const BarCallNotice());
    await tester.pump();
    expect(find.text('La barra te llama'), findsOneWidget);
    expect(channelCalls, contains('show La barra te llama'));
    await tester.tap(find.text('Ya voy'));
    await tester.pump();
    expect(link.answered, 1);
    expect(find.text('La barra te llama'), findsNothing);

    link.fakeNotices.add(const BarReadyNotice());
    await tester.pump();
    expect(channelCalls, contains('show Pedido listo'));
    await link.fakeNotices.close();
  });

  testWidgets('the cart asks: send to the bar or only note it', (tester) async {
    final chosen = <bool?>[];
    Widget cart({required bool linked, List<String> soldOut = const []}) => Scaffold(
          body: CartReviewContent(
            cart: [
              CartEntry(
                  name: 'Poker', price: 5000, category: ProductCategory.standard, quantity: 2),
            ],
            count: 2,
            total: 10000,
            submitting: false,
            linkedToBar: linked,
            soldOut: soldOut,
            onChangeQty: (_, __) {},
            onEditNote: (_) {},
            onSubmit: chosen.add,
          ),
        );
    await pump(tester, cart(linked: false), []);
    await tester.tap(find.text('Agregar a la mesa (2)'));
    await pump(tester, cart(linked: true), []);
    await tester.tap(find.text('Enviar a la barra (2)'));
    await tester.tap(find.text('Solo anotar, sin pedirlo a la barra'));
    expect(chosen, [null, true, false]);

    await pump(tester, cart(linked: true, soldOut: ['Poker']), []);
    expect(find.textContaining('Se acabó: Poker.'), findsOneWidget);
    await tester.tap(find.text('Enviar a la barra (2)'), warnIfMissed: false);
    expect(chosen, hasLength(3));
    await tester.tap(find.text('Solo anotar, sin pedirlo a la barra'));
    expect(chosen.last, false);
  });

  testWidgets('repeating a round asks too', (tester) async {
    final chosen = <bool?>[];
    Widget dialog(bool linked) => Scaffold(
          body: OrderRepeatRoundContent(
            count: 2,
            linkedToBar: linked,
            onCancel: () {},
            onConfirm: chosen.add,
          ),
        );
    await pump(tester, dialog(false), []);
    await tester.tap(find.text('Repetir'));
    await pump(tester, dialog(true), []);
    expect(find.text('Repetir'), findsNothing);
    await tester.tap(find.text('Repetir y enviar a la barra'));
    expect(chosen, [null, true]);
  });

  testWidgets('a sold out product is only noted when the waiter insists', (tester) async {
    final answers = <bool>[];
    await pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => answers.add(await askSoldOut(context, 'Poker')),
          child: const Text('abrir'),
        ),
      ),
      [],
    );
    for (final option in ['Elegir otra cosa', 'Ya lo serví, anotarlo']) {
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Se acabó: Poker'), findsOneWidget);
      await tester.tap(find.text(option));
      await tester.pumpAndSettle();
    }
    expect(answers, [false, true]);
  });

  testWidgets('Pedidos shows what is ready, sold out or only noted', (tester) async {
    PendingRadarItem item(int id, int session, String name, {bool? toBar}) => PendingRadarItem(
          item: OrderItemEntity(
            id: id,
            tableSessionId: session,
            productName: name,
            price: 5000,
            quantity: 2,
            category: ProductCategory.standard,
            orderedAt: DateTime.now(),
            status: OrderItemStatus.pending,
            isPaid: false,
            toBar: toBar,
          ),
          tableNumber: session,
        );
    final link = _FakeLink(
      const BarLinkState(
        config: _config,
        connection: BarConnection.online,
        screens: 1,
        readyItemIds: {1, 2},
        outItemIds: {3},
      ),
    );
    await pump(tester, const RadarScreen(), [
      barLinkProvider.overrideWith(() => link),
      radarClockProvider.overrideWith((ref) => Stream.value(DateTime.now())),
      pendingRadarItemsProvider.overrideWith(
        (ref) => Stream.value([
          item(1, 1, 'Poker', toBar: true),
          item(2, 2, 'Poker', toBar: true),
          item(3, 2, 'Mojito', toBar: true),
          item(4, 2, 'Soda'),
        ]),
      ),
      pendingRadarCountProvider.overrideWith((ref) => 4),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('La barra ve tus pedidos'), findsOneWidget);
    expect(find.text('Todo listo'), findsOneWidget); // only table 1 is complete
    expect(find.text('Listo'), findsNWidgets(2));
    expect(find.text('Se acabó'), findsOneWidget);
    expect(find.text('Solo anotado: no se pidió a la barra'), findsOneWidget);

    await tester.tap(find.text('Barra'));
    await tester.pumpAndSettle();
    expect(find.text('Listo'), findsOneWidget);
    expect(find.text('Se acabó'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

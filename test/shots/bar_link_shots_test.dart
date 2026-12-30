import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_base/core/theme/app_theme.dart';
import 'package:the_base/core/theme/theme_provider.dart';
import 'package:the_base/core/widgets/pwa_dialog.dart';
import 'package:the_base/core/widgets/pwa_sheet.dart';
import 'package:the_base/features/bar_link/data/bar_socket.dart';
import 'package:the_base/features/bar_link/presentation/providers/bar_link_provider.dart';
import 'package:the_base/features/bar_link/presentation/screens/join_bar_screen.dart';
import 'package:the_base/features/bar_link/presentation/widgets/bar_link_section.dart';
import 'package:the_base/features/bar_link/presentation/widgets/bar_link_sync.dart';
import 'package:the_base/features/orders/domain/entities/order_item_entity.dart';
import 'package:the_base/features/orders/domain/entities/pending_radar_item.dart';
import 'package:the_base/features/orders/presentation/providers/order_providers.dart';
import 'package:the_base/features/orders/presentation/widgets/add_item_sub_sheets.dart';
import 'package:the_base/features/orders/presentation/widgets/table_order_sheets.dart';
import 'package:the_base/features/radar/presentation/providers/radar_providers.dart';
import 'package:the_base/features/radar/presentation/screens/radar_screen.dart';
import 'package:the_base/features/settings/data/app_update_installer.dart';
import 'package:the_base/features/settings/domain/app_update.dart';
import 'package:the_base/features/settings/presentation/providers/maintenance_providers.dart';
import 'package:the_base/features/settings/presentation/widgets/update_dialog.dart';

import '../support/real_fonts.dart';

/// Imágenes de la conexión con la barra y del actualizador:
/// `SHOTS_DIR=carpeta flutter test test/shots`.
final _dir = Platform.environment['SHOTS_DIR'];

const _online = BarLinkState(
  config: BarLinkConfig(code: null, name: 'Camilo', deviceId: 'x'),
  connection: BarConnection.online,
  screens: 1,
  readyItemIds: {1, 2},
  outItemIds: {3},
  soldOut: ['Mojito'],
);

class _Link extends BarLinkNotifier {
  _Link(this.initial);

  final BarLinkState initial;

  @override
  BarLinkState build() => initial;
  @override
  void start() {}
}

class _Installer extends AppUpdateInstaller {
  @override
  Future<File> download(
    AppRelease release, {
    required void Function(int received, int? total) onProgress,
    required DownloadCancel cancel,
  }) {
    onProgress(12300000, 26000000);
    return Future.any([]);
  }
}

OrderItemEntity _item(int id, int session, String name, {bool? toBar, String? note}) =>
    OrderItemEntity(
      id: id,
      tableSessionId: session,
      productName: name,
      price: 5000,
      quantity: 2,
      category: ProductCategory.standard,
      orderedAt: DateTime.now().subtract(Duration(minutes: id * 2)),
      status: OrderItemStatus.pending,
      isPaid: false,
      note: note,
      toBar: toBar,
    );

void main() {
  setUpAll(loadRealFonts);

  void shot(
    String name,
    Widget body, {
    double height = 640,
    BarLinkState link = _online,
    void Function(BuildContext)? open,
    Future<void> Function(WidgetTester)? after,
  }) =>
      testWidgets(name, skip: _dir == null, (tester) async {
        tester.view.physicalSize = Size(390, height);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        PendingRadarItem pending(OrderItemEntity i) =>
            PendingRadarItem(item: i, tableNumber: i.tableSessionId);
        final key = GlobalKey();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              barLinkProvider.overrideWith(() => _Link(link)),
              appUpdateInstallerProvider.overrideWithValue(_Installer()),
              radarClockProvider.overrideWith((ref) => Stream.value(DateTime.now())),
              pendingRadarCountProvider.overrideWith((ref) => 5),
              pendingRadarItemsProvider.overrideWith(
                (ref) => Stream.value([
                  pending(_item(1, 1, 'Cerveza Poker', toBar: true)),
                  pending(_item(2, 2, 'Cerveza Poker', toBar: true)),
                  pending(_item(3, 2, 'Mojito de maracuyá con hierbabuena', toBar: true)),
                  pending(_item(4, 2, 'Soda Hatsu', note: 'sin hielo')),
                ]),
              ),
            ],
            child: RepaintBoundary(
              key: key,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: AppTheme.light,
                home: Scaffold(
                  body: Builder(
                    builder: (context) => open == null
                        ? body
                        : TextButton(onPressed: () => open(context), child: const Text('abrir')),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        if (open != null) await tester.tap(find.text('abrir'));
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        await after?.call(tester);
        expect(tester.takeException(), isNull);
        await tester.runAsync(() async {
          final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 1.5);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$_dir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
        });
      });

  const nothing = SizedBox.shrink();
  shot('pedidos_mesas', const RadarScreen());
  shot(
    'pedidos_barra',
    const RadarScreen(),
    after: (tester) async {
      await tester.tap(find.text('Barra'));
      await tester.pump(const Duration(milliseconds: 300));
    },
  );
  shot(
    'ajustes',
    const Padding(padding: EdgeInsets.all(16), child: BarLinkSection()),
    height: 340,
  );
  shot(
    'ajustes_esperando',
    const Padding(padding: EdgeInsets.all(16), child: BarLinkSection()),
    height: 340,
    link: _online.copyWith(waiting: true),
  );
  shot(
    'ajustes_sin_conectar',
    const Padding(padding: EdgeInsets.all(16), child: BarLinkSection()),
    height: 340,
    link: const BarLinkState(),
  );
  shot(
    'ajustes_sacado',
    const Padding(padding: EdgeInsets.all(16), child: BarLinkSection()),
    height: 340,
    link: const BarLinkState(refused: true),
  );
  shot('unirse', const JoinBarScreen(code: null), link: const BarLinkState());
  shot(
    'unirse_esperando',
    const JoinBarScreen(code: null),
    link: _online.copyWith(waiting: true),
  );
  shot('pedidos_esperando', const RadarScreen(), link: _online.copyWith(waiting: true));
  shot(
    'conectar',
    nothing,
    open: (c) => showPwaDialog<void>(context: c, builder: (_) => const BarLinkDialog()),
  );
  shot('llamada', Stack(children: [BarCallDialog(onAnswer: () {})]));
  shot(
    'carrito',
    nothing,
    open: (c) => showPwaSheet<void>(
      context: c,
      builder: (_) => CartReviewContent(
        cart: [
          CartEntry(name: 'Cerveza Poker', price: 5000, category: ProductCategory.standard),
          CartEntry(name: 'Mojito', price: 15000, category: ProductCategory.standard),
        ],
        count: 2,
        total: 20000,
        submitting: false,
        linkedToBar: true,
        soldOut: const ['Mojito'],
        onChangeQty: (_, __) {},
        onEditNote: (_) {},
        onSubmit: (_) {},
      ),
    ),
  );
  shot(
    'item',
    nothing,
    open: (c) => showPwaSheet<void>(
      context: c,
      builder: (_) => OrderItemActionSheet(
        item: _item(1, 1, 'Cerveza Poker', toBar: true),
        otherTables: const [],
        linkedToBar: true,
        onToBar: (_) {},
        onQuantity: (_, __) {},
        onNote: (_) {},
        onMove: (_) {},
        onRepeat: (_) {},
        onCancel: () {},
        onDelete: () {},
      ),
    ),
    after: (tester) async {
      await tester.tap(find.bySemanticsLabel('Agregar uno'));
      await tester.pump();
    },
  );
  shot(
    'actualizar',
    nothing,
    height: 420,
    open: (c) => showUpdateDialog(
      c,
      const AppRelease(
        version: '1.18.0',
        name: '',
        notes: '',
        pageUrl: 'https://x',
        apk: ApkAsset(name: 'a.apk', url: 'https://x/a.apk', size: 26000000),
      ),
    ),
    after: (tester) async {
      await tester.tap(find.text('Actualizar'));
      await tester.pump(const Duration(milliseconds: 300));
    },
  );
}

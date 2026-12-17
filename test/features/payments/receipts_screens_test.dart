import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:the_base/core/errors/failures.dart';
import 'package:the_base/core/errors/result.dart';
import 'package:the_base/features/dashboard/domain/repositories/i_dashboard_repository.dart';
import 'package:the_base/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:the_base/features/dashboard/presentation/screens/legalization_screen.dart';
import 'package:the_base/features/payments/domain/entities/payment_receipt_entity.dart';
import 'package:the_base/features/payments/presentation/screens/comprobantes_screen.dart';
import 'package:the_base/features/payments/presentation/screens/standalone_transfer_screen.dart';

class _FakeDashboardRepository implements IDashboardRepository {
  final legalized = <int>[];
  Result<void> result = const Ok(null);

  @override
  Future<Result<void>> legalizeTransfer(int receiptId) async {
    legalized.add(receiptId);
    return result;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

PaymentReceiptEntity _receipt(
  int id, {
  bool legalized = false,
  int session = 4,
  int tip = 0,
  String? code = '48213907',
}) =>
    PaymentReceiptEntity(
      id: id,
      tableSessionId: session,
      amountPaid: 45000,
      changeGiven: 0,
      tipAmount: tip,
      paymentMethod: PaymentMethod.transfer,
      transferMethod: TransferMethod.nequi,
      isLegalizedInCaja: legalized,
      verificationCode: code,
      paidAt: DateTime(2026, 5, 3, 21, 15),
    );

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_CO', null);
  });

  void tallScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// El aviso arma su temporizador tras la animación de entrada: avanzar a pasos.
  Future<void> drainToast(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  Widget app(Widget screen, List<Override> overrides) {
    final router = GoRouter(
      initialLocation: '/screen',
      routes: [
        GoRoute(path: '/', builder: (_, __) => const Scaffold()),
        GoRoute(path: '/screen', builder: (_, __) => screen),
      ],
    );
    return ProviderScope(
      overrides: overrides,
      child: MaterialApp.router(routerConfig: router),
    );
  }

  group('LegalizationScreen', () {
    List<Override> overrides(
      List<PaymentReceiptEntity> receipts, [
      _FakeDashboardRepository? repo,
    ]) =>
        [
          allTransferReceiptsProvider
              .overrideWith((ref) => Stream.value(receipts)),
          if (repo != null) dashboardRepositoryProvider.overrideWithValue(repo),
        ];

    testWidgets('lists pending transfers with counters in both tabs',
        (tester) async {
      tallScreen(tester);
      await tester.pumpWidget(app(
        const LegalizationScreen(),
        overrides([_receipt(1), _receipt(2), _receipt(3, legalized: true)]),
      ));
      await tester.pump();

      expect(find.text('Legalizar Transferencias'), findsOneWidget);
      expect(find.text('PENDIENTE'), findsNWidgets(2));
      expect(find.text('LEGALIZADA'), findsNothing);
      expect(find.text('COBRADO EN CAJA'), findsNWidgets(2));
      expect(find.text('2'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('Mesa 4'), findsNWidgets(2));
      expect(find.text('48213907'), findsNWidgets(2));
    });

    testWidgets('legalized tab shows no COBRADO EN CAJA button',
        (tester) async {
      tallScreen(tester);
      await tester.pumpWidget(app(
        const LegalizationScreen(),
        overrides([_receipt(1), _receipt(3, legalized: true)]),
      ));
      await tester.pump();

      await tester.tap(find.text('Legalizadas'));
      await tester.pump();

      expect(find.text('LEGALIZADA'), findsOneWidget);
      expect(find.text('PENDIENTE'), findsNothing);
      expect(find.text('COBRADO EN CAJA'), findsNothing);
    });

    testWidgets('standalone receipt reads Cobro Suelto and tip is shown',
        (tester) async {
      tallScreen(tester);
      await tester.pumpWidget(app(
        const LegalizationScreen(),
        overrides([_receipt(1, session: 0, tip: 5000, code: null)]),
      ));
      await tester.pump();

      expect(find.text('Cobro Suelto'), findsOneWidget);
      expect(find.text('Propina: \$ 5.000'), findsOneWidget);
      expect(find.text('Código:'), findsNothing);
    });

    testWidgets('empty states match the PWA copy', (tester) async {
      tallScreen(tester);
      await tester.pumpWidget(app(const LegalizationScreen(), overrides([])));
      await tester.pump();

      expect(find.text('Sin transferencias pendientes'), findsOneWidget);
      expect(find.text('Todas las transferencias han sido verificadas en caja.'),
          findsOneWidget);

      await tester.tap(find.text('Legalizadas'));
      await tester.pump();
      expect(find.text('Sin transferencias legalizadas'), findsOneWidget);
    });

    testWidgets('COBRADO EN CAJA legalizes that receipt and toasts',
        (tester) async {
      tallScreen(tester);
      final repo = _FakeDashboardRepository();
      await tester.pumpWidget(app(
        const LegalizationScreen(),
        overrides([_receipt(7)], repo),
      ));
      await tester.pump();

      await tester.tap(find.text('COBRADO EN CAJA'));
      await tester.pump();
      await tester.pump();

      expect(repo.legalized, [7]);
      expect(find.text('Transferencia de \$ 45.000 legalizada.'), findsOneWidget);
      await drainToast(tester);
    });

    testWidgets('a failed legalization shows the error', (tester) async {
      tallScreen(tester);
      final repo = _FakeDashboardRepository()
        ..result = const Err(DatabaseFailure(message: 'sin conexion'));
      await tester.pumpWidget(app(
        const LegalizationScreen(),
        overrides([_receipt(7)], repo),
      ));
      await tester.pump();

      await tester.tap(find.text('COBRADO EN CAJA'));
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('sin conexion'), findsOneWidget);
      await drainToast(tester);
    });
  });

  group('ComprobantesScreen', () {
    testWidgets('empty state', (tester) async {
      tallScreen(tester);
      await tester.pumpWidget(app(
        const ComprobantesScreen(),
        [transferPhotosProvider.overrideWith((ref) async => [])],
      ));
      await tester.pump();

      expect(find.text('Comprobantes'), findsOneWidget);
      expect(find.text('Sin comprobantes'), findsOneWidget);
      expect(
        find.text(
            'Las fotos de transferencias y capturas sueltas aparecerán aquí.'),
        findsOneWidget,
      );
    });
  });

  group('StandaloneTransferScreen', () {
    testWidgets('initial state shows the audit rule and both capture buttons',
        (tester) async {
      tallScreen(tester);
      await tester.pumpWidget(app(const StandaloneTransferScreen(), []));
      await tester.pump();

      expect(find.text('Comprobante Suelto (Informativo)'), findsOneWidget);
      expect(find.text('REGISTRO INFORMATIVO / AUDITORÍA'), findsOneWidget);
      expect(find.textContaining('NO se suma ni se resta'), findsOneWidget);
      expect(find.text('TOMAR FOTO'), findsOneWidget);
      expect(find.text('GALERÍA'), findsOneWidget);
    });
  });
}

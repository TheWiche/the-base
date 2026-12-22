import '../../base_management/data/models/waiter_base_transaction.dart';
import '../../base_management/domain/entities/base_transaction_entity.dart';
import '../../base_management/domain/entities/wallet_summary.dart';
import '../../billing/data/models/payment_receipt.dart';
import '../../orders/data/models/order_item.dart';
import '../../orders/domain/entities/order_item_entity.dart';
import '../../payments/domain/entities/payment_receipt_entity.dart';
import '../../shift_history/data/models/shift_snapshot.dart';
import '../../tables/data/models/table_session.dart';
import '../../tables/domain/entities/table_session_entity.dart';
import '../../tips/data/models/tip_entry.dart';
import '../domain/entities/shift_report.dart';

/// Todo lo operativo del turno, tal como está guardado en la base.
final class ShiftData {
  const ShiftData({
    required this.transactions,
    required this.sessions,
    required this.items,
    required this.receipts,
    this.tips = const [],
  });

  final List<WaiterBaseTransaction> transactions;
  final List<TableSession> sessions;
  final List<OrderItem> items;
  final List<PaymentReceipt> receipts;

  /// Propinas anotadas en el turno. Solo suman al reporte: no tocan las cuentas.
  final List<TipEntry> tips;
}

/// El cierre no puede continuar: el motivo viene listo para mostrarse.
final class ShiftClosingException implements Exception {
  const ShiftClosingException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Resultado de preparar el cierre: el snapshot a guardar y su reporte.
final class ShiftClosing {
  const ShiftClosing({required this.snapshot, required this.report});

  final ShiftSnapshot snapshot;
  final ShiftReport report;
}

/// Cálculos del cierre de jornada, sin tocar la base de datos.
///
/// Todo se reconstruye a partir de [ShiftData] (lo guardado en Isar) y nunca
/// de lo que muestra la interfaz: así un doble toque o un estado viejo en
/// pantalla no pueden duplicar ni corromper el registro del turno.
abstract final class ShiftClosingCalculator {
  /// Totales del turno con las mismas reglas que los providers del monedero
  /// (`enrichedWalletSummaryProvider`).
  static WalletSummary walletSummary(ShiftData data) {
    var initialBase = 0;
    var increases = 0;
    var decreases = 0;
    var liquorDebt = 0;
    for (final t in data.transactions) {
      switch (t.type) {
        case TransactionType.initial:
          initialBase += t.amount;
        case TransactionType.increase:
          increases += t.amount;
        case TransactionType.decrease:
          decreases += t.amount;
        case TransactionType.liquorAdjustment:
          liquorDebt += t.amount;
        case TransactionType.liquorSettlement:
          liquorDebt -= t.amount;
      }
    }

    var verifiedTransfers = 0;
    var transferTips = 0;
    var standaloneTransfers = 0;
    var cashPayments = 0;
    for (final r in data.receipts) {
      if (r.paymentMethod == PaymentMethod.cash) {
        cashPayments += r.amountPaid - r.changeGiven;
      } else if (r.tableSessionId == 0) {
        standaloneTransfers += r.amountPaid;
      } else {
        transferTips += r.tipAmount;
        if (r.isLegalizedInCaja) verifiedTransfers += r.amountPaid;
      }
    }

    var servedStandard = 0;
    var verifiedLiquor = 0;
    final verifiedSessions = <int>{
      for (final r in data.receipts)
        if (r.paymentMethod == PaymentMethod.cash || r.isLegalizedInCaja) r.tableSessionId,
    };
    for (final item in data.items) {
      final lineTotal = item.price * item.quantity;
      if (item.category == ProductCategory.standard && item.status == OrderItemStatus.delivered) {
        servedStandard += lineTotal;
      }
      if (item.category == ProductCategory.liquor &&
          item.isPaid &&
          verifiedSessions.contains(item.tableSessionId)) {
        verifiedLiquor += lineTotal;
      }
    }

    return WalletSummary(
      transactions: const [],
      initialBase: initialBase,
      totalIncreases: increases,
      totalDecreases: decreases,
      totalLiquorDebt: liquorDebt,
      verifiedTransfersTotal: verifiedTransfers,
      cashPaymentsTotal: cashPayments,
      servedStandardItemsTotal: servedStandard,
      transferTipsTotal: transferTips,
      verifiedLiquorPaymentsTotal: verifiedLiquor,
      standaloneTransfersTotal: standaloneTransfers,
    );
  }

  /// Reporte de ventas del turno (`computeShiftReport` de la PWA).
  static ShiftReport report(ShiftData data, {DateTime? now}) {
    final endedAt = now ?? DateTime.now();
    final sessionById = {for (final s in data.sessions) s.id: s};

    final tables = <int, ShiftReportTable>{};
    final categories = <String, ShiftReportLine>{};
    final products = <String, ShiftReportLine>{};

    var grossSales = 0;
    var standardSales = 0;
    var liquorSales = 0;
    var unitsSold = 0;
    var cancelledCount = 0;

    for (final item in data.items) {
      if (item.status == OrderItemStatus.cancelled) {
        cancelledCount += 1;
        continue;
      }
      final session = sessionById[item.tableSessionId];
      if (session == null) continue;

      final total = item.price * item.quantity;
      grossSales += total;
      unitsSold += item.quantity;
      if (item.category == ProductCategory.liquor) {
        liquorSales += total;
      } else {
        standardSales += total;
      }

      final menuCategory = item.menuCategory?.trim();
      final catName = (menuCategory != null && menuCategory.isNotEmpty)
          ? menuCategory
          : (item.category == ProductCategory.liquor ? 'Licores' : 'Otros');
      categories[catName] = _addLine(categories[catName], catName, item.quantity, total);

      final prodName = item.productName.trim();
      products[prodName] = _addLine(products[prodName], prodName, item.quantity, total);

      final row = tables[item.tableSessionId] ??
          ShiftReportTable(
            tableNumber: session.tableNumber,
            apodo: session.apodo,
            openedAt: session.openedAt,
            closedAt: session.closedAt,
            units: 0,
            total: 0,
            cash: 0,
            transfer: 0,
          );
      tables[item.tableSessionId] =
          row.copyWith(units: row.units + item.quantity, total: row.total + total);
    }

    var cashSales = 0;
    var transferSales = 0;
    var standaloneTransfers = 0;
    var tipsTotal = 0;
    for (final r in data.receipts) {
      final isTransfer = r.paymentMethod == PaymentMethod.transfer;
      if (isTransfer && r.tableSessionId == 0) {
        standaloneTransfers += r.amountPaid;
        continue;
      }
      final net = r.amountPaid - r.changeGiven;
      tipsTotal += r.tipAmount;
      if (isTransfer) {
        transferSales += r.amountPaid;
      } else {
        cashSales += net;
      }
      final row = tables[r.tableSessionId];
      if (row != null) {
        tables[r.tableSessionId] = isTransfer
            ? row.copyWith(transfer: row.transfer + r.amountPaid)
            : row.copyWith(cash: row.cash + net);
      }
    }

    for (final tip in data.tips) {
      tipsTotal += tip.amount;
    }

    int byTotal(ShiftReportLine a, ShiftReportLine b) {
      final byAmount = b.total.compareTo(a.total);
      if (byAmount != 0) return byAmount;
      final byUnits = b.units.compareTo(a.units);
      if (byUnits != 0) return byUnits;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    }

    final tableList = tables.values.toList()
      ..sort((a, b) => a.tableNumber.compareTo(b.tableNumber));

    final initial = data.transactions.where((t) => t.type == TransactionType.initial).toList();
    DateTime? startedAt;
    if (initial.isNotEmpty) {
      startedAt = initial.first.timestamp;
    } else if (data.transactions.isNotEmpty) {
      startedAt = data.transactions.map((t) => t.timestamp).reduce((a, b) => a.isBefore(b) ? a : b);
    }

    return ShiftReport(
      startedAt: startedAt,
      endedAt: endedAt,
      tablesCount: tableList.length,
      unitsSold: unitsSold,
      grossSales: grossSales,
      standardSales: standardSales,
      liquorSales: liquorSales,
      cashSales: cashSales,
      transferSales: transferSales,
      standaloneTransfers: standaloneTransfers,
      tipsTotal: tipsTotal,
      avgTicket: tableList.isEmpty ? 0 : (grossSales / tableList.length).round(),
      cancelledCount: cancelledCount,
      categories: categories.values.toList()..sort(byTotal),
      products: products.values.toList()..sort(byTotal),
      tables: tableList,
    );
  }

  /// Valida que el turno pueda cerrarse y arma el snapshot a guardar.
  ///
  /// Lanza [ShiftClosingException] si no hay turno, si quedan mesas abiertas,
  /// pedidos por entregar o transferencias sin legalizar. Con eso, llamarlo dos
  /// veces seguidas falla la segunda: el turno ya fue borrado.
  static ShiftClosing prepare(ShiftData data, {DateTime? now}) {
    if (!data.transactions.any((t) => t.type == TransactionType.initial)) {
      throw const ShiftClosingException('No hay un turno activo para finalizar.');
    }

    final open = data.sessions.where((s) => s.status != TableStatus.closed).toList()
      ..sort((a, b) => a.tableNumber.compareTo(b.tableNumber));
    if (open.isNotEmpty) {
      throw ShiftClosingException(
        'Aún hay mesas abiertas: ${open.map((s) => 'Mesa ${s.tableNumber}').join(', ')}.',
      );
    }

    final pending = data.items.where((i) => i.status == OrderItemStatus.pending).length;
    if (pending > 0) {
      throw ShiftClosingException(
        'Aún hay $pending ${pending == 1 ? 'pedido pendiente' : 'pedidos pendientes'} sin entregar.',
      );
    }

    final unlegalized = data.receipts
        .where((r) => r.paymentMethod == PaymentMethod.transfer && !r.isLegalizedInCaja)
        .length;
    if (unlegalized > 0) {
      throw ShiftClosingException(
        'Aún hay $unlegalized ${unlegalized == 1 ? 'transferencia sin legalizar' : 'transferencias sin legalizar'}.',
      );
    }

    final at = now ?? DateTime.now();
    final summary = walletSummary(data);
    final report = ShiftClosingCalculator.report(data, now: at);

    final snapshot = ShiftSnapshot()
      ..snapshotAt = at
      ..initialBase = summary.initialBase
      ..totalIncreases = summary.totalIncreases
      ..totalDecreases = summary.totalDecreases
      ..totalLiquorDebt = summary.totalLiquorDebt
      ..verifiedTransfersTotal = summary.verifiedTransfersTotal
      ..cashPaymentsTotal = summary.cashPaymentsTotal
      ..servedStandardItemsTotal = summary.servedStandardItemsTotal
      ..transferTipsTotal = summary.transferTipsTotal
      ..standaloneTransfersTotal = summary.standaloneTransfersTotal
      ..cashInHand = summary.expectedCashInHand
      ..totalDebt = summary.totalDebt
      ..availableBalance = summary.availableBalance
      ..netProfit = summary.netProfit
      ..reportJson = report.encode();

    return ShiftClosing(snapshot: snapshot, report: report);
  }

  static ShiftReportLine _addLine(
    ShiftReportLine? current,
    String name,
    int units,
    int total,
  ) =>
      ShiftReportLine(
        name: name,
        units: (current?.units ?? 0) + units,
        total: (current?.total ?? 0) + total,
      );
}

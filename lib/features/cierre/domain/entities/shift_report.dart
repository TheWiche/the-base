import 'dart:convert';

/// Una línea agregada del reporte (categoría o producto): unidades y total.
final class ShiftReportLine {
  const ShiftReportLine({
    required this.name,
    required this.units,
    required this.total,
  });

  final String name;
  final int units;
  final int total;

  Map<String, Object?> toJson() => {'name': name, 'units': units, 'total': total};

  factory ShiftReportLine.fromJson(Map<String, Object?> json) => ShiftReportLine(
        name: json['name'] as String? ?? '',
        units: (json['units'] as num?)?.toInt() ?? 0,
        total: (json['total'] as num?)?.toInt() ?? 0,
      );
}

/// Venta de una mesa dentro del turno.
final class ShiftReportTable {
  const ShiftReportTable({
    required this.tableNumber,
    required this.openedAt,
    required this.units,
    required this.total,
    required this.cash,
    required this.transfer,
    this.apodo,
    this.closedAt,
  });

  final int tableNumber;
  final String? apodo;
  final DateTime openedAt;
  final DateTime? closedAt;
  final int units;
  final int total;
  final int cash;
  final int transfer;

  /// Igual que `tableInline` de la PWA: `Apodo · M3` o `Mesa 3`.
  String get inline {
    final a = apodo?.trim();
    return (a == null || a.isEmpty) ? 'Mesa $tableNumber' : '$a · M$tableNumber';
  }

  ShiftReportTable copyWith({int? units, int? total, int? cash, int? transfer}) =>
      ShiftReportTable(
        tableNumber: tableNumber,
        apodo: apodo,
        openedAt: openedAt,
        closedAt: closedAt,
        units: units ?? this.units,
        total: total ?? this.total,
        cash: cash ?? this.cash,
        transfer: transfer ?? this.transfer,
      );

  Map<String, Object?> toJson() => {
        'tableNumber': tableNumber,
        'apodo': apodo,
        'openedAt': openedAt.millisecondsSinceEpoch,
        'closedAt': closedAt?.millisecondsSinceEpoch,
        'units': units,
        'total': total,
        'cash': cash,
        'transfer': transfer,
      };

  factory ShiftReportTable.fromJson(Map<String, Object?> json) {
    final closed = (json['closedAt'] as num?)?.toInt();
    return ShiftReportTable(
      tableNumber: (json['tableNumber'] as num?)?.toInt() ?? 0,
      apodo: json['apodo'] as String?,
      openedAt: DateTime.fromMillisecondsSinceEpoch(
          (json['openedAt'] as num?)?.toInt() ?? 0),
      closedAt:
          closed == null ? null : DateTime.fromMillisecondsSinceEpoch(closed),
      units: (json['units'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
      cash: (json['cash'] as num?)?.toInt() ?? 0,
      transfer: (json['transfer'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Lo que el mesero vendió durante el turno (`ShiftReport` de la PWA).
///
/// [grossSales] es el valor de todos los productos no cancelados servidos a
/// mesas: responde "¿cuánto vendió el mesero?".
final class ShiftReport {
  const ShiftReport({
    required this.startedAt,
    required this.endedAt,
    required this.tablesCount,
    required this.unitsSold,
    required this.grossSales,
    required this.standardSales,
    required this.liquorSales,
    required this.cashSales,
    required this.transferSales,
    required this.standaloneTransfers,
    required this.tipsTotal,
    required this.avgTicket,
    required this.cancelledCount,
    required this.categories,
    required this.products,
    required this.tables,
  });

  final DateTime? startedAt;
  final DateTime endedAt;
  final int tablesCount;
  final int unitsSold;
  final int grossSales;
  final int standardSales;
  final int liquorSales;
  final int cashSales;
  final int transferSales;
  final int standaloneTransfers;
  final int tipsTotal;
  final int avgTicket;
  final int cancelledCount;
  final List<ShiftReportLine> categories;
  final List<ShiftReportLine> products;
  final List<ShiftReportTable> tables;

  Map<String, Object?> toJson() => {
        'startedAt': startedAt?.millisecondsSinceEpoch,
        'endedAt': endedAt.millisecondsSinceEpoch,
        'tablesCount': tablesCount,
        'unitsSold': unitsSold,
        'grossSales': grossSales,
        'standardSales': standardSales,
        'liquorSales': liquorSales,
        'cashSales': cashSales,
        'transferSales': transferSales,
        'standaloneTransfers': standaloneTransfers,
        'tipsTotal': tipsTotal,
        'avgTicket': avgTicket,
        'cancelledCount': cancelledCount,
        'categories': [for (final c in categories) c.toJson()],
        'products': [for (final p in products) p.toJson()],
        'tables': [for (final t in tables) t.toJson()],
      };

  String encode() => jsonEncode(toJson());

  factory ShiftReport.fromJson(Map<String, Object?> json) {
    List<T> list<T>(String key, T Function(Map<String, Object?>) build) => [
          for (final raw in (json[key] as List<Object?>? ?? const []))
            build((raw as Map).cast<String, Object?>()),
        ];
    final started = (json['startedAt'] as num?)?.toInt();
    return ShiftReport(
      startedAt:
          started == null ? null : DateTime.fromMillisecondsSinceEpoch(started),
      endedAt: DateTime.fromMillisecondsSinceEpoch(
          (json['endedAt'] as num?)?.toInt() ?? 0),
      tablesCount: (json['tablesCount'] as num?)?.toInt() ?? 0,
      unitsSold: (json['unitsSold'] as num?)?.toInt() ?? 0,
      grossSales: (json['grossSales'] as num?)?.toInt() ?? 0,
      standardSales: (json['standardSales'] as num?)?.toInt() ?? 0,
      liquorSales: (json['liquorSales'] as num?)?.toInt() ?? 0,
      cashSales: (json['cashSales'] as num?)?.toInt() ?? 0,
      transferSales: (json['transferSales'] as num?)?.toInt() ?? 0,
      standaloneTransfers: (json['standaloneTransfers'] as num?)?.toInt() ?? 0,
      tipsTotal: (json['tipsTotal'] as num?)?.toInt() ?? 0,
      avgTicket: (json['avgTicket'] as num?)?.toInt() ?? 0,
      cancelledCount: (json['cancelledCount'] as num?)?.toInt() ?? 0,
      categories: list('categories', ShiftReportLine.fromJson),
      products: list('products', ShiftReportLine.fromJson),
      tables: list('tables', ShiftReportTable.fromJson),
    );
  }

  /// Devuelve null si [source] está vacío o dañado (snapshots antiguos).
  static ShiftReport? tryDecode(String? source) {
    if (source == null || source.isEmpty) return null;
    try {
      final decoded = jsonDecode(source);
      if (decoded is! Map) return null;
      return ShiftReport.fromJson(decoded.cast<String, Object?>());
    } catch (_) {
      return null;
    }
  }
}

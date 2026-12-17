import 'package:intl/intl.dart';

/// COP (Colombian Peso) currency formatting extensions.
///
/// Colombia uses period as the thousands separator and comma as the decimal
/// separator — the opposite of en-US. All monetary values in Bonanza are
/// stored as integers (centavos are not used), so decimal display is omitted.
extension CopFormatX on int {
  static final NumberFormat _compact = NumberFormat.compactCurrency(
    locale: 'es_CO',
    symbol: '\$',
    decimalDigits: 0,
  );

  /// Dot-grouped digits of the absolute value, e.g. `300.000`.
  static String _grouped(int value) => value.abs().toString().replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (_) => '.',
      );

  /// Full COP format, same as the PWA: `$ 300.000` / `-$ 50.000`.
  String get toCop => this < 0 ? '-\$ ${_grouped(this)}' : '\$ ${_grouped(this)}';

  /// Compact COP format: `$300k`  (useful in tight UI spaces like badges).
  String get toCopCompact => _compact.format(this);

  /// Absolute value formatted as COP (useful for displaying debts without sign).
  String get toAbsCop => '\$ ${_grouped(this)}';

  /// Sign-aware: shows `+$ 100.000`, `-$ 50.000` or `$ 0`.
  String get toSignedCop {
    if (this > 0) return '+\$ ${_grouped(this)}';
    if (this < 0) return '-\$ ${_grouped(this)}';
    return '\$ 0';
  }

  /// True if this represents a zero balance.
  bool get isZeroBalance => this == 0;

  /// True if this is a positive balance.
  bool get isPositive => this > 0;

  /// True if this represents a debt.
  bool get isDebt => this < 0;
}

extension NullableIntCopX on int? {
  /// Returns `$0` for null values — safe for display without null checks.
  String get toCopSafe => (this ?? 0).toCop;
}

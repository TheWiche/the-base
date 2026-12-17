import '../../../../core/errors/result.dart';
import '../entities/shift_report.dart';

/// Defines the contract for shift-close operations.
abstract interface class ICierreRepository {
  /// Live sales report of the running shift (feeds the Cierre preview).
  Stream<ShiftReport> watchShiftReport();

  /// Closes the shift atomically.
  ///
  /// Inside ONE write transaction it re-reads every operational collection,
  /// re-validates the closing preconditions (active shift, no open tables, no
  /// pending radar items, no unlegalized transfers), saves the [ShiftSnapshot]
  /// with its report and wipes the operational data. Nothing is taken from the
  /// UI, so a double tap or stale screen cannot duplicate or corrupt the shift:
  /// the second call finds the shift already wiped and fails.
  ///
  /// Clears: [TableSession], [OrderItem], [PaymentReceipt], [WaiterBaseTransaction].
  /// Preserves: [ShiftSnapshot] (history accumulates) and the product catalog.
  /// Resets the table counter once the transaction has committed.
  Future<Result<void>> finalizeShift();
}

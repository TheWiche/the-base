import 'package:flutter_test/flutter_test.dart';
import 'package:the_base/features/base_management/domain/entities/base_transaction_entity.dart';
import 'package:the_base/features/base_management/domain/entities/wallet_summary.dart';
import 'package:the_base/features/base_management/domain/liquor_charges.dart';

BaseTransactionEntity _adjust(int id, int amount, String note, int minute) => BaseTransactionEntity(
      id: id,
      type: TransactionType.liquorAdjustment,
      amount: amount,
      timestamp: DateTime(2026, 1, 1, 20, minute),
      note: note,
    );

void main() {
  group('openLiquorCharges', () {
    test('keeps untouched charges', () {
      final open = openLiquorCharges([_adjust(1, 90000, 'Ron ×1', 0)]);
      expect(open.map((t) => t.amount), [90000]);
    });

    test('a cancelled bottle is no longer payable', () {
      final open = openLiquorCharges([
        _adjust(1, 90000, 'Ron ×1', 0),
        _adjust(2, -90000, '${liquorCancelPrefix}Ron ×1', 5),
      ]);
      expect(open, isEmpty);
    });

    test('cancellation is taken off the latest charge of the same product', () {
      final open = openLiquorCharges([
        _adjust(1, 90000, 'Ron ×1', 0),
        _adjust(2, 120000, 'Whisky ×1', 1),
        _adjust(3, 180000, 'Ron ×2', 2),
        _adjust(4, -90000, '${liquorCancelPrefix}Ron ×1', 3),
      ]);
      expect(open.map((t) => [t.note, t.amount]), [
        ['Ron ×1', 90000],
        ['Whisky ×1', 120000],
        ['Ron ×2', 90000],
      ]);
    });

    test('ignores settlements and other types', () {
      final open = openLiquorCharges([
        _adjust(1, 90000, 'Ron ×1', 0),
        BaseTransactionEntity(
          id: 2,
          type: TransactionType.liquorSettlement,
          amount: 90000,
          timestamp: DateTime(2026, 1, 1, 21),
        ),
      ]);
      expect(open, hasLength(1));
    });
  });

  group('negative liquor adjustment', () {
    final cancelled = _adjust(1, -90000, '${liquorCancelPrefix}Ron ×1', 0);

    test('is shown as a cancelled bottle, never a negative number', () {
      expect(cancelled.displayLabel, 'Licor cancelado');
      expect(cancelled.displayPrefix, '−');
      expect(cancelled.displayAmount, 90000);
    });

    test('lowers the liquor debt', () {
      final summary = WalletSummary.fromTransactions([
        _adjust(1, 90000, 'Ron ×1', 0),
        cancelled,
      ]);
      expect(summary.totalLiquorDebt, 0);
    });
  });
}

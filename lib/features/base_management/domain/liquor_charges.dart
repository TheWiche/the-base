import 'entities/base_transaction_entity.dart';

/// Prefix of the note of a negative liquor adjustment (a cancelled bottle).
const String liquorCancelPrefix = 'Cancelado: ';

/// Bottles still owed: every cancellation is taken off the latest charge of the
/// same product, so a cancelled bottle no longer shows up as payable.
///
/// Mirrors `openLiquorCharges` of the PWA. Amounts of the returned entities are
/// what remains owed on each charge; fully cancelled charges are dropped.
List<BaseTransactionEntity> openLiquorCharges(
  List<BaseTransactionEntity> transactions,
) {
  String productOf(String note) => note.replaceFirst(RegExp(r' ×\d+$'), '');

  final ordered = transactions.where((t) => t.type == TransactionType.liquorAdjustment).toList()
    ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

  final charges = <BaseTransactionEntity>[];
  for (final t in ordered) {
    if (t.amount >= 0) {
      charges.add(t);
      continue;
    }
    final product = productOf((t.note ?? '').replaceFirst(liquorCancelPrefix, ''));
    var remaining = -t.amount;
    for (var i = charges.length - 1; i >= 0 && remaining > 0; i--) {
      if (productOf(charges[i].note ?? '') != product) continue;
      final taken = remaining < charges[i].amount ? remaining : charges[i].amount;
      final left = charges[i].amount - taken;
      remaining -= taken;
      if (left == 0) {
        charges.removeAt(i);
      } else {
        charges[i] = charges[i].copyWith(amount: left);
      }
    }
  }
  return charges;
}

/// Propina del turno. Informativa: no afecta base, deuda ni efectivo esperado.
final class TipEntity {
  const TipEntity({
    required this.id,
    required this.amount,
    required this.createdAt,
    this.tableSessionId,
    this.tableNumber,
  });

  final int id;
  final int amount;
  final DateTime createdAt;
  final int? tableSessionId;
  final int? tableNumber;
}

/// Suma de las propinas.
int sumTips(Iterable<TipEntity> tips) => tips.fold(0, (sum, t) => sum + t.amount);

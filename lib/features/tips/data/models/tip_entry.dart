import 'package:isar/isar.dart';

part 'tip_entry.g.dart';

/// Una propina que recibió el mesero durante el turno.
///
/// Es solo informativa: nunca cambia la base, la deuda ni el efectivo esperado.
/// Se borra al cerrar la jornada, igual que el resto de lo operativo.
@Collection(accessor: 'tips')
class TipEntry {
  Id id = Isar.autoIncrement;

  /// Monto en COP. Siempre positivo.
  late int amount;

  /// Mesa de la que vino, cuando se sabe.
  int? tableSessionId;
  int? tableNumber;

  @Index()
  late DateTime createdAt;
}

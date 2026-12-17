import '../../../../core/errors/result.dart';
import '../repositories/i_cierre_repository.dart';

/// Delegates the shift-finalization to [ICierreRepository].
///
/// The repository re-validates the Cierre Blindado conditions inside the same
/// transaction that writes the snapshot, so this class adds no checks of its own.
final class FinalizeShiftUseCase {
  const FinalizeShiftUseCase(this._repository);

  final ICierreRepository _repository;

  Future<Result<void>> call() => _repository.finalizeShift();
}

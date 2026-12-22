import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/tip_repository.dart';
import '../../domain/tip_entity.dart';

final tipRepositoryProvider = Provider<TipRepository>((ref) => const TipRepository());

/// Propinas del turno, la más nueva primero.
final tipsProvider = StreamProvider<List<TipEntity>>((ref) {
  return ref.watch(tipRepositoryProvider).watchTips();
});

/// Suma de las propinas del turno.
final tipsTotalProvider = Provider<int>((ref) {
  return sumTips(ref.watch(tipsProvider).valueOrNull ?? const []);
});

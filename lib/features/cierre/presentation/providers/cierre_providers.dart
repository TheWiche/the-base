import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../base_management/presentation/providers/base_wallet_providers.dart';
import '../../../dashboard/presentation/providers/dashboard_providers.dart';
import '../../../orders/presentation/providers/order_providers.dart';
import '../../data/repositories/cierre_repository_impl.dart';
import '../../domain/entities/cierre_blocker.dart';
import '../../domain/entities/shift_report.dart';
import '../../domain/repositories/i_cierre_repository.dart';
import '../../domain/usecases/finalize_shift_usecase.dart';

// ── Dependency injection ───────────────────────────────────────────────────────

final cierreRepositoryProvider = Provider<ICierreRepository>(
  (ref) => CierreRepositoryImpl(),
);

final finalizeShiftUseCaseProvider = Provider<FinalizeShiftUseCase>(
  (ref) => FinalizeShiftUseCase(ref.read(cierreRepositoryProvider)),
);

// ── Live sales report ─────────────────────────────────────────────────────────

/// Sales report of the running shift, rebuilt on every write to the operational
/// collections. Shown in the Cierre preview (same data the snapshot will save).
final shiftReportProvider = StreamProvider.autoDispose<ShiftReport>((ref) {
  return ref.read(cierreRepositoryProvider).watchShiftReport();
});

// ── Derived count providers ────────────────────────────────────────────────────

/// Count of transfer receipts NOT yet legalized by the cashier.
/// Derived from [allTransferReceiptsProvider] — no extra Isar query.
final unlegalizedTransferCountProvider = Provider<int>((ref) {
  return ref.watch(pendingTransfersProvider).length;
});

/// Total COP amount locked in pending legalization.
final unlegalizedTransferTotalProvider = Provider<int>((ref) {
  return ref.watch(pendingTransfersProvider).fold(
        0,
        (sum, r) => sum + r.amountPaid,
      );
});

// ── Cierre Blindado validation ────────────────────────────────────────────────

/// Computes the [CierreValidationResult] by checking all four blocking conditions:
///
///   0. [NoShiftInitializedBlocker]    — no initial base has been created
///   1. [PendingRadarBlocker]          — items still pending in El Radar
///   2. [OpenTablesBlocker]            — sessions with status open/partiallyPaid
///   3. [UnlegalizedTransfersBlocker]  — transfers not confirmed in register
///
/// This is a synchronous [Provider] that combines reactive sub-providers.
/// Every Isar write that changes any of these conditions triggers an automatic
/// re-evaluation — the Cierre screen stays current with no manual polling.
final cierreValidationProvider = Provider<CierreValidationResult>((ref) {
  final hasBase = ref.watch(hasInitialBaseProvider);
  final radarCount = ref.watch(pendingRadarCountProvider);
  final activeSessions = ref.watch(activeSessionsProvider).valueOrNull ?? [];
  final unlegalizedCount = ref.watch(unlegalizedTransferCountProvider);
  final unlegalizedTotal = ref.watch(unlegalizedTransferTotalProvider);

  final blockers = <CierreBlocker>[];

  // Never evaluate blockers on half-loaded data.
  final isLoading = ref.watch(baseWalletProvider).isLoading ||
      ref.watch(pendingRadarItemsProvider).isLoading ||
      ref.watch(activeSessionsProvider).isLoading ||
      ref.watch(allTransferReceiptsProvider).isLoading;

  // Block #0: Shift not initialized or no valid movements recorded.
  final summary = ref.watch(baseWalletProvider).valueOrNull;
  final hasValidMovements = hasBase && (summary?.transactions.isNotEmpty ?? false);
  if (!hasValidMovements) {
    blockers.add(const NoShiftInitializedBlocker());
  }

  if (radarCount > 0) {
    blockers.add(PendingRadarBlocker(count: radarCount));
  }

  if (activeSessions.isNotEmpty) {
    blockers.add(OpenTablesBlocker(sessions: activeSessions));
  }

  if (unlegalizedCount > 0) {
    blockers.add(UnlegalizedTransfersBlocker(
      count: unlegalizedCount,
      totalPending: unlegalizedTotal,
    ));
  }

  return CierreValidationResult(blockers: blockers, isLoading: isLoading);
});


import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/notifications/notification_service.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../providers/bar_link_provider.dart';

/// Long enough for a slow network and for a dead connection to be noticed and reopened.
const _unsentNotice = Duration(seconds: 10);

/// Keeps this phone's orders on the bar screen while the app is open, on any page, and
/// tells the waiter what the bar answers.
class BarLinkSync extends ConsumerStatefulWidget {
  const BarLinkSync({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<BarLinkSync> createState() => _BarLinkSyncState();
}

class _BarLinkSyncState extends ConsumerState<BarLinkSync> with WidgetsBindingObserver {
  late final BarLinkNotifier _link = ref.read(barLinkProvider.notifier);
  late final StreamSubscription<BarNotice> _notices;
  Timer? _unsentTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _notices = _link.notices.listen(_onNotice);
    // The provider cannot change while the widgets are being built.
    scheduleMicrotask(() {
      if (mounted) _link.start();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_notices.cancel());
    _unsentTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _link.wake();
  }

  OverlayState? get _overlay =>
      ref.read(appRouterProvider).routerDelegate.navigatorKey.currentState?.overlay;

  /// A real notification: it sounds and vibrates also with the screen locked, and obeys the
  /// phone's silent mode.
  void _onNotice(BarNotice notice) {
    switch (notice) {
      case BarReadyNotice():
        unawaited(NotificationService.showBarReady());
      case BarOutNotice(:final products):
        final message = 'Se acabó: ${products.join(', ')}. Avísale al cliente.';
        AppToast.errorOn(_overlay, message);
        unawaited(NotificationService.showBarOut(message));
      case BarCallNotice():
        unawaited(NotificationService.showBarCall());
      case BarAcceptedNotice():
        AppToast.successOn(_overlay, 'La caja te aceptó: ya le llegan tus pedidos.');
        unawaited(NotificationService.showBarAccepted());
    }
  }

  void _onUnsent(int unsent) {
    _unsentTimer?.cancel();
    if (unsent == 0) return;
    // Outside Pedidos the waiter would believe the order had reached the bar.
    _unsentTimer = Timer(_unsentNotice, () {
      final reason =
          ref.read(barLinkProvider).waiting ? 'Falta que te acepten en la caja' : 'Sin conexión';
      AppToast.errorOn(
        _overlay,
        '$reason: la barra no ha visto tu último pedido. Pídelo de palabra.',
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(barLinkProvider.select((s) => s.unsent), (_, unsent) => _onUnsent(unsent));
    ref.listen(barLinkProvider.select((s) => s.readyItemIds.isEmpty), (_, none) {
      if (none) unawaited(NotificationService.cancelBarReady());
    });
    final called = ref.watch(barLinkProvider.select((s) => s.calledAt != null));
    return Stack(
      children: [
        widget.child,
        if (called)
          BarCallDialog(
            onAnswer: () {
              _link.answerCall();
              unawaited(NotificationService.cancelBarCall());
            },
          ),
      ],
    );
  }
}

/// Above any open sheet: the bar is waiting for this waiter.
class BarCallDialog extends StatelessWidget {
  const BarCallDialog({super.key, required this.onAnswer});

  final VoidCallback onAnswer;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Positioned.fill(
      child: Material(
        color: Colors.black.withValues(alpha: 0.7),
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 360),
            margin: const EdgeInsets.all(20),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(LucideIcons.bellRing, size: 56, color: AppColors.primary),
                const SizedBox(height: 12),
                Text(
                  'La barra te llama',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: onAnswer,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text(
                    'Ya voy',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

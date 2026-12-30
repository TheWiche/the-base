import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../bar_link/data/bar_socket.dart';
import '../../../bar_link/presentation/providers/bar_link_provider.dart';
import '../../../settings/presentation/providers/maintenance_providers.dart';
import '../../domain/catalog_sync.dart';

/// Sincroniza el menú con el del bar sin que el mesero haga nada (`CatalogAutoSync`
/// de la PWA): al abrir la app, al volver a ella tras un rato y cuando la barra avisa
/// que cambió. Sin red no pasa nada; la app sigue operando con el menú guardado.
class CatalogAutoSync extends ConsumerStatefulWidget {
  const CatalogAutoSync({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<CatalogAutoSync> createState() => _CatalogAutoSyncState();
}

class _CatalogAutoSyncState extends ConsumerState<CatalogAutoSync> with WidgetsBindingObserver {
  static const _minGap = Duration(minutes: 5);

  /// Quien cambia el menú suele cambiar varios productos seguidos.
  static const _menuDelay = Duration(seconds: 2);
  Timer? _menuTimer;
  DateTime? _lastAttempt;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_run()));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _menuTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final last = _lastAttempt;
    if (state == AppLifecycleState.resumed &&
        (last == null || DateTime.now().difference(last) >= _minGap)) {
      unawaited(_run());
    }
  }

  /// La barra dice qué menú tiene, para que nadie cobre esta noche el precio viejo.
  void _onBarMenu(int version) {
    _menuTimer?.cancel();
    if (version > ref.read(catalogSyncServiceProvider).info.installedVersion) {
      _menuTimer = Timer(_menuDelay, () => unawaited(_run()));
    }
  }

  Future<void> _run() async {
    if (_running) return;
    _running = true;
    _lastAttempt = DateTime.now();
    try {
      final res = await ref.read(catalogSyncServiceProvider).sync();
      if (!mounted || res is! CatalogUpdated) return;
      final overlay = ref.read(appRouterProvider).routerDelegate.navigatorKey.currentState?.overlay;
      final changes = res.changes;
      AppToast.infoOn(
        overlay,
        'Menú actualizado: ${changes.isEmpty ? 'v${res.version}' : changes}',
      );
    } finally {
      _running = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      // Al volver la conexión se revisa otra vez, por si antes no se pudo descargar.
      barLinkProvider.select((s) => s.connection == BarConnection.online ? s.menuVersion : 0),
      (_, version) => _onBarMenu(version),
    );
    return widget.child;
  }
}

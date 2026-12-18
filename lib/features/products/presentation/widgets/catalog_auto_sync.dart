import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../settings/presentation/providers/maintenance_providers.dart';
import '../../domain/catalog_sync.dart';

/// Sincroniza el menú con el catálogo remoto sin que el mesero haga nada
/// (`CatalogAutoSync` de la PWA): al abrir la app y al volver a ella tras un
/// rato. Sin red no pasa nada; la app sigue operando con el menú guardado.
class CatalogAutoSync extends ConsumerStatefulWidget {
  const CatalogAutoSync({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<CatalogAutoSync> createState() => _CatalogAutoSyncState();
}

class _CatalogAutoSyncState extends ConsumerState<CatalogAutoSync> with WidgetsBindingObserver {
  static const _minGap = Duration(minutes: 5);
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

  Future<void> _run() async {
    if (_running) return;
    _running = true;
    _lastAttempt = DateTime.now();
    try {
      final res = await ref.read(catalogSyncServiceProvider).sync();
      if (!mounted || res is! CatalogUpdated) return;
      final parts = [
        if (res.updatedCount > 0) '${res.updatedCount} act.',
        if (res.addedCount > 0) '${res.addedCount} nuevos',
        if (res.removedCount > 0) '${res.removedCount} retirados',
      ];
      final overlay = ref.read(appRouterProvider).routerDelegate.navigatorKey.currentState?.overlay;
      AppToast.infoOn(
        overlay,
        'Menú actualizado automáticamente (${parts.isEmpty ? 'v${res.version}' : parts.join(', ')})',
      );
    } finally {
      _running = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

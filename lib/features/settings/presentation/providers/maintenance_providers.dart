import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/settings/category_order_provider.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../products/data/services/catalog_sync_service.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../data/app_update_installer.dart';
import '../../data/app_update_service.dart';

/// Sincronización del menú con el `catalog.json` de la PWA.
final catalogSyncServiceProvider = Provider<CatalogSyncService>((ref) {
  final categories = ref.read(categoryOrderProvider.notifier);
  return CatalogSyncService(
    repository: ref.read(productRepositoryProvider),
    prefs: ref.read(sharedPreferencesProvider),
    readCategoryOrder: () => ref.read(categoryOrderProvider),
    writeCategoryOrder: categories.setOrder,
  );
});

/// Búsqueda de nuevas versiones de la app.
final appUpdateServiceProvider = Provider<AppUpdateService>((ref) => AppUpdateService());

/// Descarga e instalación de la versión nueva.
final appUpdateInstallerProvider = Provider<AppUpdateInstaller>((ref) => AppUpdateInstaller());

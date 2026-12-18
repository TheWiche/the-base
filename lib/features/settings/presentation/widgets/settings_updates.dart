import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/pwa_formatters.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/pwa_dialog.dart';
import '../../../../core/widgets/pwa_dialog_actions.dart';
import '../../../products/domain/catalog_sync.dart';
import '../../domain/app_update.dart';
import '../providers/maintenance_providers.dart';
import 'settings_section.dart';

/// Abre [url] fuera de la app (navegador / gestor de descargas).
typedef UrlOpener = Future<bool> Function(Uri url);

Future<bool> openExternally(Uri url) => launchUrl(url, mode: LaunchMode.externalApplication);

TextStyle _body(BuildContext context, {double size = 12.5}) => TextStyle(
      fontFamily: 'Nunito',
      fontSize: size,
      height: 1.5,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );

/// Botón de borde primario de 44 px de las secciones de Ajustes.
class _OutlineAction extends StatelessWidget {
  const _OutlineAction({
    required this.label,
    required this.icon,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: OutlinedButton(
        onPressed: busy ? null : onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          disabledForegroundColor: AppColors.primary.withValues(alpha: 0.5),
          side: BorderSide(
            color: busy ? AppColors.primary.withValues(alpha: 0.5) : AppColors.primary,
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (busy)
              const SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
              )
            else
              Icon(icon, size: 15),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                fontFamily: 'Nunito',
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "CATÁLOGO REMOTO (PWA)": sincroniza precios y productos con `catalog.json`.
class CatalogSection extends ConsumerStatefulWidget {
  const CatalogSection({super.key});

  @override
  ConsumerState<CatalogSection> createState() => _CatalogSectionState();
}

class _CatalogSectionState extends ConsumerState<CatalogSection> {
  bool _syncing = false;
  CatalogSyncInfoView? _info;

  @override
  void initState() {
    super.initState();
    _info = _readInfo();
  }

  CatalogSyncInfoView _readInfo() {
    final i = ref.read(catalogSyncServiceProvider).info;
    return CatalogSyncInfoView(i.installedVersion, i.lastSyncAt);
  }

  Future<void> _sync() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    final overlay = Overlay.of(context, rootOverlay: true);
    try {
      final res = await ref.read(catalogSyncServiceProvider).sync(force: true);
      switch (res) {
        case CatalogUpdated():
          final parts = [
            if (res.updatedCount > 0) '${res.updatedCount} actualizados',
            if (res.addedCount > 0) '${res.addedCount} nuevos',
            if (res.removedCount > 0) '${res.removedCount} retirados',
          ];
          AppToast.successOn(
            overlay,
            'Menú v${res.version}: ${parts.isEmpty ? 'sincronizado' : parts.join(', ')}',
          );
        case CatalogUpToDate():
          AppToast.infoOn(overlay, 'El menú ya está al día (v${res.version})');
        case CatalogOffline():
          AppToast.infoOn(overlay, 'Sin conexión a internet. Sigues operando offline.');
        case CatalogSyncError():
          AppToast.errorOn(overlay, res.message);
      }
    } finally {
      if (mounted) {
        setState(() {
          _syncing = false;
          _info = _readInfo();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final info = _info!;
    final at = info.lastSyncAt;
    return SettingsSection(
      icon: LucideIcons.refreshCw,
      title: 'CATÁLOGO REMOTO (PWA)',
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Versión instalada: v${info.version}',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                Text(
                  at == null ? 'Pendiente de red' : 'Sync: ${formatDateShort(at)}',
                  style: _body(context).copyWith(height: 1.2),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Cuando hay internet, la app sincroniza precios y productos nuevos de catalog.json '
              'sin borrar tus ítems personalizados ni productos marcados como agotados.',
              style: _body(context),
            ),
            const SizedBox(height: 12),
            _OutlineAction(
              label: _syncing ? 'Buscando cambios...' : 'Actualizar menú ahora',
              icon: LucideIcons.refreshCw,
              busy: _syncing,
              onPressed: _sync,
            ),
          ],
        ),
      ),
    );
  }
}

/// Versión instalada del catálogo y última sincronización (solo para mostrar).
class CatalogSyncInfoView {
  const CatalogSyncInfoView(this.version, this.lastSyncAt);

  final int version;
  final DateTime? lastSyncAt;
}

/// "ACTUALIZACIÓN DE LA APP": busca un release nuevo y abre la descarga del APK.
class AppUpdateSection extends ConsumerStatefulWidget {
  const AppUpdateSection({super.key, required this.installedVersion, this.opener = openExternally});

  /// Versión instalada (`1.15.1`); null mientras se lee del sistema.
  final String? installedVersion;
  final UrlOpener opener;

  @override
  ConsumerState<AppUpdateSection> createState() => _AppUpdateSectionState();
}

class _AppUpdateSectionState extends ConsumerState<AppUpdateSection> {
  bool _checking = false;
  AppRelease? _pending;

  Future<void> _check() async {
    final installed = widget.installedVersion;
    if (_checking || installed == null) return;
    setState(() => _checking = true);
    final overlay = Overlay.of(context, rootOverlay: true);
    try {
      final res = await ref.read(appUpdateServiceProvider).check(installed);
      if (!mounted) return;
      switch (res) {
        case AppUpdateAvailable():
          setState(() => _pending = res.release);
          await showUpdateDialog(context, res.release, opener: widget.opener);
        case AppUpToDate():
          setState(() => _pending = null);
          AppToast.successOn(overlay, 'Ya tienes la última versión (v${res.version})');
        case AppUpdateOffline():
          AppToast.infoOn(overlay, 'Sin conexión a internet. No se pudo buscar actualizaciones.');
        case AppUpdateError():
          AppToast.errorOn(overlay, res.message);
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pending = _pending;
    return SettingsSection(
      icon: LucideIcons.download,
      title: 'ACTUALIZACIÓN DE LA APP',
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              pending == null
                  ? 'Busca una versión nueva de The Base. Tus datos se conservan al actualizar.'
                  : 'Hay una versión nueva disponible: v${pending.version}.',
              style: _body(context).copyWith(
                color: pending == null ? scheme.onSurfaceVariant : scheme.onSurface,
                fontWeight: pending == null ? FontWeight.w400 : FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            if (pending == null)
              _OutlineAction(
                label: _checking ? 'Buscando...' : 'Buscar actualización',
                icon: LucideIcons.download,
                busy: _checking || widget.installedVersion == null,
                onPressed: _check,
              )
            else
              SizedBox(
                height: 44,
                child: FilledButton.icon(
                  onPressed: () => showUpdateDialog(context, pending, opener: widget.opener),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(LucideIcons.download, size: 15),
                  label: Text(
                    'Descargar v${pending.version}',
                    style: const TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Diálogo "Nueva versión disponible" con las notas del release.
Future<void> showUpdateDialog(
  BuildContext context,
  AppRelease release, {
  UrlOpener opener = openExternally,
}) {
  return showPwaDialog<void>(
    context: context,
    builder: (dialogContext) {
      final scheme = Theme.of(dialogContext).colorScheme;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Nueva versión v${release.version}',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: scheme.onSurface,
            ),
          ),
          if (release.notes.isNotEmpty) ...[
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 180),
              child: SingleChildScrollView(
                child: Text(release.notes, style: _body(dialogContext, size: 13.5)),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'Se descargará el APK. Ábrelo desde las descargas para instalarlo sobre la versión '
            'actual: tus datos se conservan.',
            style: _body(dialogContext, size: 13),
          ),
          const SizedBox(height: 16),
          PwaDialogActions(
            confirmLabel: 'Descargar',
            onConfirm: () async {
              final navigator = Navigator.of(dialogContext);
              final overlay = Overlay.of(dialogContext, rootOverlay: true);
              final opened = await opener(Uri.parse(release.downloadUrl));
              if (!opened) {
                AppToast.errorOn(overlay, 'No se pudo abrir la descarga');
                return;
              }
              navigator.pop();
            },
          ),
        ],
      );
    },
  );
}

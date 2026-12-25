import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/pwa_dialog.dart';
import '../../../../core/widgets/pwa_dialog_actions.dart';
import '../../data/app_update_installer.dart';
import '../../domain/app_update.dart';
import '../providers/maintenance_providers.dart';
import 'settings_updates.dart' show UrlOpener, openExternally;

/// "Nueva versión": descarga el APK aquí mismo, con progreso, y abre el instalador.
Future<void> showUpdateDialog(
  BuildContext context,
  AppRelease release, {
  UrlOpener opener = openExternally,
}) {
  return showPwaDialog<void>(
    context: context,
    // Tocar afuera sin querer no debe botar una descarga a medias.
    barrierDismissible: false,
    builder: (_) => UpdateDialogContent(release: release, opener: opener),
  );
}

enum _Step { offer, downloading, downloaded, failed }

class UpdateDialogContent extends ConsumerStatefulWidget {
  const UpdateDialogContent({super.key, required this.release, required this.opener});

  final AppRelease release;
  final UrlOpener opener;

  @override
  ConsumerState<UpdateDialogContent> createState() => _UpdateDialogContentState();
}

class _UpdateDialogContentState extends ConsumerState<UpdateDialogContent> {
  late _Step _step = widget.release.apk == null ? _Step.failed : _Step.offer;
  late String _error = 'Esta versión todavía no tiene la app para tu celular.';
  int _received = 0;
  int? _total;
  DownloadCancel? _cancel;
  File? _apk;

  @override
  void dispose() {
    _cancel?.cancel();
    super.dispose();
  }

  Future<void> _download() async {
    final cancel = _cancel = DownloadCancel();
    setState(() {
      _step = _Step.downloading;
      _received = 0;
      _total = widget.release.apk?.size;
    });
    try {
      final apk = await ref.read(appUpdateInstallerProvider).download(
        widget.release,
        cancel: cancel,
        onProgress: (received, total) {
          if (!mounted || cancel.isCancelled) return;
          setState(() {
            _received = received;
            _total = total;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _apk = apk;
        _step = _Step.downloaded;
      });
      await _install();
    } on DownloadCancelled {
      return;
    } on DownloadCorrupt {
      _fail('La descarga llegó dañada. Intenta de nuevo.');
    } on FileSystemException {
      _fail('No se pudo guardar la descarga. Revisa que el celular tenga espacio.');
    } catch (e) {
      debugPrint('[Update] $e');
      _fail('No se pudo descargar. Revisa el internet e intenta de nuevo.');
    }
  }

  Future<void> _install() async {
    try {
      await ref.read(appUpdateInstallerProvider).install(_apk!);
    } catch (e) {
      debugPrint('[Update] $e');
      _fail('No se pudo abrir el instalador de Android.');
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _error = message;
      _step = _Step.failed;
    });
  }

  Future<void> _openInBrowser() async {
    final opened = await widget.opener(Uri.parse(widget.release.downloadUrl));
    if (!opened) {
      _fail('No se pudo abrir el navegador.');
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final release = widget.release;
    TextStyle body(double size) => TextStyle(
          fontFamily: 'Nunito',
          fontSize: size,
          height: 1.5,
          color: scheme.onSurfaceVariant,
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          switch (_step) {
            _Step.offer => 'Nueva versión v${release.version}',
            _Step.downloading => 'Descargando v${release.version}',
            _Step.downloaded => 'Lista para instalar',
            _Step.failed => 'No se pudo actualizar',
          },
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        ...switch (_step) {
          _Step.offer => [
              if (release.notes.isNotEmpty) ...[
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 180),
                  child: SingleChildScrollView(child: Text(release.notes, style: body(13.5))),
                ),
                const SizedBox(height: 8),
              ],
              Text(
                'Se descarga e instala aquí mismo. Tus datos se conservan.',
                style: body(13),
              ),
              const SizedBox(height: 16),
              PwaDialogActions(confirmLabel: 'Actualizar', onConfirm: _download),
            ],
          _Step.downloading => [
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: _total == null ? null : (_received / _total!).clamp(0, 1).toDouble(),
                  minHeight: 10,
                  color: AppColors.primary,
                  backgroundColor: scheme.outline,
                ),
              ),
              const SizedBox(height: 8),
              Text(downloadProgressText(_received, _total), style: body(13)),
              const SizedBox(height: 16),
              _WideButton(label: 'Cancelar', onTap: () => Navigator.of(context).pop()),
            ],
          _Step.downloaded => [
              Text(
                'Toca "Instalar" en el aviso de Android. Si te pide permiso para instalar '
                'apps, actívalo para The Base y vuelve atrás.',
                style: body(13.5),
              ),
              const SizedBox(height: 16),
              PwaDialogActions(confirmLabel: 'Instalar', onConfirm: _install),
            ],
          _Step.failed => [
              Text(_error, style: body(13.5)),
              const SizedBox(height: 16),
              if (release.apk != null)
                PwaDialogActions(confirmLabel: 'Reintentar', onConfirm: _download)
              else
                _WideButton(label: 'Cerrar', onTap: () => Navigator.of(context).pop()),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => unawaited(_openInBrowser()),
                child: Text(
                  'Descargar por el navegador',
                  style: body(13).copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
        },
      ],
    );
  }
}

/// "12,3 de 24,1 MB (51 %)"
String downloadProgressText(int received, int? total) {
  String mb(int bytes) => (bytes / 1000000).toStringAsFixed(1).replaceAll('.', ',');
  if (total == null || total <= 0) return '${mb(received)} MB';
  final percent = (received * 100 ~/ total).clamp(0, 100);
  return '${mb(received)} de ${mb(total)} MB ($percent %)';
}

class _WideButton extends StatelessWidget {
  const _WideButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(44),
        foregroundColor: scheme.onSurface,
        side: BorderSide(color: scheme.outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Text(
        label,
        style: const TextStyle(fontFamily: 'Nunito', fontSize: 14, fontWeight: FontWeight.w700),
      ),
    );
  }
}

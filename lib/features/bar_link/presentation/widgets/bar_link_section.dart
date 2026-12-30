import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/pwa_dialog.dart';
import '../../../../core/widgets/pwa_prompts.dart';
import '../../../settings/presentation/widgets/settings_section.dart';
import '../../data/bar_socket.dart';
import '../providers/bar_link_provider.dart';
import 'bar_link_form.dart';

TextStyle _text(double size, FontWeight weight, Color? color) =>
    TextStyle(fontFamily: 'Nunito', fontSize: size, fontWeight: weight, color: color);

/// "Pantalla de la barra" in Configuración (`BarLinkSection` de la PWA).
class BarLinkSection extends ConsumerWidget {
  const BarLinkSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final link = ref.watch(barLinkProvider);
    final notifier = ref.read(barLinkProvider.notifier);
    final scheme = Theme.of(context).colorScheme;
    final config = link.config;
    final divider = Divider(height: 1, color: scheme.outline);

    void openLinkDialog() => showPwaDialog<void>(
          context: context,
          builder: (_) => BarLinkDialog(config: config),
        );

    Future<void> confirmUnlink() async {
      final ok = await showPwaConfirm(
        context: context,
        title: '¿Desconectar de la barra?',
        message: 'Tus pedidos se quitan de la pantalla de la barra. '
            'En este celular no se borra nada.',
        confirmLabel: 'Desconectar',
        confirmColor: AppColors.primary,
      );
      if (ok) notifier.unlink();
    }

    final String title;
    final String detail;
    if (config != null) {
      title = '${link.waiting ? 'Pediste entrar' : 'Conectado'} como ${config.name}';
      detail = link.connection != BarConnection.online
          ? 'Sin conexión'
          : link.waiting
              ? 'Falta que te acepten en la caja'
              : 'En línea';
    } else {
      title = 'Enviar mis pedidos a la barra';
      detail = link.refused
          ? 'La caja no te dejó entrar, o te sacó. Puedes pedirlo otra vez.'
          : 'Opcional y con internet. La caja ve tus pedidos, tus mesas y lo que cobras. '
              'El apodo de la mesa no se envía.';
    }

    return SettingsSection(
      icon: LucideIcons.monitorSmartphone,
      title: 'PANTALLA DE LA BARRA',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Row(
            title: title,
            detail: detail,
            trailing: config == null
                ? FilledButton.icon(
                    onPressed: openLinkDialog,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(LucideIcons.link2, size: 15),
                    label: Text('Conectar', style: _text(13, FontWeight.w800, null)),
                  )
                : OutlinedButton(
                    onPressed: confirmUnlink,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      foregroundColor: scheme.onSurface,
                      side: BorderSide(color: scheme.outline),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text('Desconectar', style: _text(13, FontWeight.w800, null)),
                  ),
          ),
          if (config != null) ...[
            divider,
            _Row(
              title: 'Mi nombre en la barra',
              detail: config.name,
              trailing: const Icon(LucideIcons.penLine, size: 16, color: AppColors.primary),
              onTap: openLinkDialog,
            ),
          ],
          if (link.refused) ...[
            divider,
            InkWell(
              onTap: notifier.dismissRefused,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Text(
                  'Ya no uso la barra',
                  style: _text(13, FontWeight.w700, scheme.onSurfaceVariant),
                ),
              ),
            ),
          ],
          divider,
          _Row(
            title: 'Caja, cocina y administración',
            detail: 'Con la contraseña del bar: pedidos, mesas, ventas y menú',
            trailing: Icon(LucideIcons.chevronRight, size: 18, color: scheme.onSurface),
            onTap: () => context.push(AppRoutes.barScreen),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.title, required this.detail, required this.trailing, this.onTap});

  final String title;
  final String detail;
  final Widget trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: _text(14, FontWeight.w700, scheme.onSurface)),
                  Text(detail, style: _text(12, FontWeight.w400, scheme.onSurfaceVariant)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            trailing,
          ],
        ),
      ),
    );
  }
}

/// With [config] it changes the name of a phone that is already connected.
class BarLinkDialog extends StatelessWidget {
  const BarLinkDialog({super.key, this.config});

  final BarLinkConfig? config;

  @override
  Widget build(BuildContext context) {
    final renaming = config != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          renaming ? 'Mi nombre en la barra' : 'Conectar con la barra',
          style: _text(17, FontWeight.w800, Theme.of(context).colorScheme.onSurface),
        ),
        const SizedBox(height: 12),
        BarLinkForm(
          code: config?.code,
          confirmLabel: renaming ? 'Guardar' : 'Conectar',
          busyLabel: renaming ? 'Guardando…' : 'Conectando…',
          onDone: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

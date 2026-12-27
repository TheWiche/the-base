import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/bar_link.dart';
import '../providers/bar_link_provider.dart';
import '../widgets/bar_link_form.dart';

/// Where an invitation to the bar opens (`JoinBarScreen` de la PWA). Android brings the link here
/// through `InviteActivity`.
class JoinBarScreen extends ConsumerWidget {
  const JoinBarScreen({super.key, required this.code});

  /// Null when the link is incomplete.
  final String? code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(barLinkProvider.select((s) => s.config));
    final scheme = Theme.of(context).colorScheme;
    final code = this.code;
    TextStyle text(double size, FontWeight weight, Color? color) =>
        TextStyle(fontFamily: 'Nunito', fontSize: size, fontWeight: weight, color: color);
    final body = text(14.5, FontWeight.w400, scheme.onSurfaceVariant);

    void leave() => context.go(AppRoutes.inicio);

    final String title;
    final List<Widget> content;
    if (code == null) {
      title = 'Este enlace no sirve';
      content = [
        Text(
          'Está incompleto. Pide que te lo manden otra vez, o escribe el código a mano.',
          style: body,
        ),
        const SizedBox(height: 16),
        BarLinkForm(onDone: leave, onCancel: leave),
      ];
    } else if (config?.code == code) {
      title = 'Ya estás conectado';
      content = [
        Text('Tus pedidos le llegan a la barra como ${config!.name}.', style: body),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: leave,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: Text('Continuar', style: text(15, FontWeight.w800, null)),
        ),
      ];
    } else {
      title = 'Conéctate a la barra';
      content = [
        Text('Código ${formatBarCode(code)}', style: body),
        const SizedBox(height: 16),
        if (config != null) ...[
          Text(
            'Ahora estás en otra barra (${formatBarCode(config.code)}). '
            'Si te conectas a esta, sales de la otra.',
            style: text(14, FontWeight.w700, AppColors.statusRed),
          ),
          const SizedBox(height: 16),
        ],
        // Once linked this same screen says so: that is the confirmation.
        BarLinkForm(key: ValueKey(code), fixedCode: code, onDone: () {}, onCancel: leave),
      ];
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) leave();
      },
      child: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: Icon(LucideIcons.monitorSmartphone, size: 44, color: AppColors.primary),
              ),
              const SizedBox(height: 12),
              Text(title, style: text(24, FontWeight.w900, scheme.onSurface)),
              const SizedBox(height: 4),
              ...content,
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/bar_socket.dart';
import '../providers/bar_link_provider.dart';
import '../widgets/bar_link_form.dart';

/// Where an invitation to the bar opens (`JoinBarScreen` de la PWA). Android brings the link here
/// through `InviteActivity`.
class JoinBarScreen extends ConsumerWidget {
  const JoinBarScreen({super.key, required this.code});

  /// While the bar accepts it, nobody has to let the phone in. Null when the link has none.
  final String? code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final link = ref.watch(barLinkProvider);
    final config = link.config;
    final scheme = Theme.of(context).colorScheme;
    TextStyle text(double size, FontWeight weight, Color? color) =>
        TextStyle(fontFamily: 'Nunito', fontSize: size, fontWeight: weight, color: color);

    void leave() => context.go(AppRoutes.inicio);

    final String title;
    final List<Widget> content;
    if (config != null && (code == null || code == config.code)) {
      title = link.waiting ? 'Falta que te acepten' : 'Ya estás conectado';
      final String detail;
      if (link.waiting) {
        detail = '${config.name}, en la caja sale que quieres entrar. Diles que toquen Aceptar.';
      } else if (link.connection == BarConnection.online) {
        detail = 'Tus pedidos le llegan a la barra como ${config.name}.';
      } else {
        detail = 'Conectando…';
      }
      content = [
        Text(detail, style: text(14.5, FontWeight.w400, scheme.onSurfaceVariant)),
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
        const SizedBox(height: 12),
        // Once connected this same screen says so, or that somebody has to accept the phone.
        BarLinkForm(key: ValueKey(code), code: code, onDone: () {}, onCancel: leave),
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

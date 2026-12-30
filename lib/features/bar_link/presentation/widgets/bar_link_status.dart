import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../data/bar_socket.dart';
import '../providers/bar_link_provider.dart';

/// One line saying whether the bar is seeing the orders. Hidden when the phone is not linked.
class BarLinkStatus extends ConsumerWidget {
  const BarLinkStatus({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final link = ref.watch(barLinkProvider);
    final text = barLinkStatusText(link);
    if (text == null) return const SizedBox.shrink();
    final fine = !link.refused &&
        !link.waiting &&
        link.unsent == 0 &&
        link.connection == BarConnection.online &&
        link.screens > 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: fine ? AppColors.statusGreen : AppColors.statusOrange,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String? barLinkStatusText(BarLinkState link) {
  if (link.refused) {
    return 'La caja no te dejó entrar, o te sacó. Conéctate de nuevo en Configuración.';
  }
  if (!link.isLinked) return null;
  final connection = link.connection;
  if (link.waiting && connection == BarConnection.online) {
    return 'Falta que te acepten en la caja. Mientras tanto, pide de palabra.';
  }
  if (link.unsent > 0 && connection != BarConnection.connecting) {
    final changes = link.unsent == 1 ? '1 cambio' : '${link.unsent} cambios';
    return connection == BarConnection.online
        ? 'Enviando $changes a la barra…'
        : 'Sin conexión: la barra no ha visto $changes. Pídelo de palabra.';
  }
  return switch (connection) {
    BarConnection.connecting => 'Conectando con la barra…',
    BarConnection.offline => 'Sin conexión con la barra',
    BarConnection.online when link.screens == 0 => 'La pantalla de la barra está apagada',
    BarConnection.online => 'La barra ve tus pedidos',
  };
}

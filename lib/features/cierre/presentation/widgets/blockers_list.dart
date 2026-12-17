import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/cierre_blocker.dart';

/// Banner rojo + una tarjeta tocable por cada condición que bloquea el cierre.
class BlockersList extends StatelessWidget {
  const BlockersList({super.key, required this.blockers});

  final List<CierreBlocker> blockers;

  @override
  Widget build(BuildContext context) {
    final n = blockers.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.statusRed.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.statusRed.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              const Icon(LucideIcons.ban, size: 28, color: AppColors.statusRed),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Cierre Bloqueado (Cierre Blindado)',
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.statusRed,
                      ),
                    ),
                    Text(
                      '$n ${n == 1 ? 'condición debe' : 'condiciones deben'} '
                      'resolverse antes de finalizar la jornada.',
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 12.5,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        for (final b in blockers) ...[
          _BlockerCard(blocker: b),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _BlockerCard extends StatelessWidget {
  const _BlockerCard({required this.blocker});

  final CierreBlocker blocker;

  @override
  Widget build(BuildContext context) {
    final (icon, title, detail, color, route, usePush) = switch (blocker) {
      NoShiftInitializedBlocker() => (
          LucideIcons.wallet,
          'Jornada No Iniciada o Sin Movimientos',
          'La jornada no ha sido iniciada previamente o no registra movimientos válidos. Ve a Billetera para iniciar turno.',
          AppColors.statusOrange,
          '/base',
          false,
        ),
      PendingRadarBlocker(:final count) => (
          LucideIcons.clipboardList,
          'Pedidos Pendientes en el Radar',
          '$count ${count == 1 ? 'ítem pendiente' : 'ítems pendientes'} sin entregar.',
          AppColors.statusOrange,
          '/radar',
          false,
        ),
      OpenTablesBlocker(:final sessions) => (
          LucideIcons.utensilsCrossed,
          'Mesas con Saldo Pendiente',
          '${sessions.length} ${sessions.length == 1 ? 'mesa abierta' : 'mesas abiertas'}: '
              '${sessions.map((s) => s.inline).join(', ')}.',
          AppColors.statusRed,
          '/tables',
          false,
        ),
      UnlegalizedTransfersBlocker(:final count, :final totalPending) => (
          LucideIcons.smartphone,
          'Transferencias sin Legalizar',
          '$count ${count == 1 ? 'transferencia' : 'transferencias'} '
              '(${totalPending.toCop}) sin verificar en caja.',
          AppColors.statusBlue,
          '/legalizacion',
          true,
        ),
    };

    return Material(
      color: color.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: color.withValues(alpha: 0.3)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => usePush ? context.push(route) : context.go(route),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, size: 28, color: color),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 12.5,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(LucideIcons.chevronRight, size: 20, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

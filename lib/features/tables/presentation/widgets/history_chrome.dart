import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/pwa_formatters.dart';
import '../../domain/entities/table_session_entity.dart';

/// Encabezado del tiquete del historial: bar, mesa, fechas y chips de factura y
/// estado (`Ticket header` de `TableHistoryDetailScreen`).
class HistoryReceiptHeader extends StatelessWidget {
  const HistoryReceiptHeader({super.key, required this.barName, required this.session});

  final String barName;
  final TableSessionEntity session;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final code = session.verificationCode;
    final apodo = session.apodo;
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        children: [
          Text(
            barName.toUpperCase(),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'SpaceMono',
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: 2,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'MESA ${session.tableNumber}${apodo != null && apodo.isNotEmpty ? ' · "$apodo"' : ''}',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'SpaceMono',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Apertura: ${formatDateShort(session.openedAt)}'
            '${session.closedAt != null ? ' · Cierre: ${formatTimeHHmm(session.closedAt!)}' : ''}',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'SpaceMono',
              fontSize: 11,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (code != null && code.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Theme.of(context).dividerColor),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.shieldCheck, size: 13, color: scheme.onSurface),
                      const SizedBox(width: 4),
                      Text(
                        'FACTURA #$code',
                        style: TextStyle(
                          fontFamily: 'SpaceMono',
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.statusGreen.withValues(alpha: dark ? 0.16 : 0.2),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.circleCheck, size: 12, color: AppColors.statusGreen),
                    SizedBox(width: 4),
                    Text(
                      'CERRADA',
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.statusGreen,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

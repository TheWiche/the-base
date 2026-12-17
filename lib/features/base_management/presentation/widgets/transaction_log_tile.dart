import 'package:flutter/material.dart';
import 'dart:ui' show FontFeature;

import '../../../../core/utils/pwa_formatters.dart';

import '../../../../core/extensions/int_extensions.dart';
import '../../domain/entities/base_transaction_entity.dart';

class TransactionLogTile extends StatelessWidget {
  const TransactionLogTile({
    super.key,
    required this.transaction,
    this.showDivider = true,
  });

  final BaseTransactionEntity transaction;
  final bool showDivider;

  /// Misma fila que TransactionRow de la PWA (icono 18 en caja de 12px de radio,
  /// etiqueta 14 bold, hora 12 y monto mono 14 bold).
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = transaction.displayColor;
    final time = formatTime12h(transaction.timestamp);
    final note = transaction.note;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        border: showDivider
            ? Border(bottom: BorderSide(color: scheme.outline))
            : null,
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(transaction.displayIcon, size: 18, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  transaction.displayLabel,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    height: 1.5,
                    color: scheme.onSurface,
                  ),
                ),
                Text(
                  note != null && note.isNotEmpty ? '$time · $note' : time,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 12,
                    height: 1.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '${transaction.displayPrefix}${transaction.amount.toCop}',
            style: TextStyle(
              fontFamily: 'SpaceMono',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              height: 1.5,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Private badge widget ───────────────────────────────────────────────────────



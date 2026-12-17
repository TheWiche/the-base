import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/table_session_entity.dart';

const tablesKStatusClosed = Color(0xFF6B6B6D);

TextStyle tablesNunito({
  required double size,
  FontWeight weight = FontWeight.w400,
  Color? color,
  double? height,
  double? letterSpacing,
  bool tabular = false,
}) =>
    TextStyle(
      fontFamily: 'Nunito',
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
    );

String tablesElapsedText(DateTime openedAt) {
  final mins = DateTime.now().difference(openedAt).inMinutes.clamp(0, 1 << 30);
  if (mins >= 60) {
    return '${mins ~/ 60}h ${(mins % 60).toString().padLeft(2, '0')}m';
  }
  return '${mins}m';
}

Color tablesElapsedColor(ColorScheme scheme, DateTime openedAt) {
  final mins = DateTime.now().difference(openedAt).inMinutes;
  if (mins >= 120) return AppColors.statusRed;
  if (mins >= 60) return AppColors.statusOrange;
  return scheme.onSurfaceVariant;
}

Color tablesStatusColor(TableStatus s) => switch (s) {
      TableStatus.open => const Color(0xFF10B981),
      TableStatus.partiallyPaid => const Color(0xFFD97706),
      TableStatus.closed => tablesKStatusClosed,
    };

String tablesStatusLabel(TableStatus s) => switch (s) {
      TableStatus.open => 'ABIERTA',
      TableStatus.partiallyPaid => 'PAGO PARCIAL',
      TableStatus.closed => 'CERRADA',
    };

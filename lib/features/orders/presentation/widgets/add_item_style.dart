import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';

TextStyle addItemSheetText(double size, FontWeight weight, Color? color,
        {double? height, bool tabular = false}) =>
    TextStyle(
      fontFamily: 'Nunito',
      fontSize: size,
      fontWeight: weight,
      height: height,
      color: color,
      fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
    );

/// `var(--card)` de la PWA.
Color addItemCardColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? AppColors.darkCard : AppColors.lightCard;

// ── Tira de categorías ────────────────────────────────────────────────────────

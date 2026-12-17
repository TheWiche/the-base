import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/theme/app_colors.dart';

TextStyle sheetT(double size, FontWeight w, Color? c, {double? height}) => TextStyle(
      fontFamily: 'Nunito',
      fontSize: size,
      fontWeight: w,
      height: height,
      color: c,
    );

Color sheetCard(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? AppColors.darkCard : AppColors.lightCard;

/// Etiqueta de sección: 11 black, tracking ancho, color primario.
class SheetSectionLabel extends StatelessWidget {
  const SheetSectionLabel(this.text, {super.key, this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      text,
      style: sheetT(11, FontWeight.w900, AppColors.primary, height: 1.45)
          .copyWith(letterSpacing: 0.55),
    );
    if (icon == null) return label;
    return Row(
      children: [
        Icon(icon, size: 15, color: AppColors.primary),
        const SizedBox(width: 6),
        label,
      ],
    );
  }
}

/// Chip de nota/modificador (seleccionable).
class SheetNoteChip extends StatelessWidget {
  const SheetNoteChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : sheetCard(context),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.primary : scheme.outline,
          ),
        ),
        child: Text(
          label,
          style:
              sheetT(12, FontWeight.w700, selected ? Colors.white : scheme.onSurface, height: 1.45),
        ),
      ),
    );
  }
}

class SheetCloseButton extends StatelessWidget {
  const SheetCloseButton({super.key, this.padding = 8});

  final double padding;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => Navigator.of(context).pop(),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: EdgeInsets.all(padding),
        child: Icon(LucideIcons.x, size: 20, color: Theme.of(context).colorScheme.onSurface),
      ),
    );
  }
}

/// Selector de cantidad redondo de 36 px (− n +).
class SheetQtyStepper extends StatelessWidget {
  const SheetQtyStepper({super.key, required this.qty, required this.onChanged});

  final int qty;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget round(IconData icon, VoidCallback? tap, Color border, Color fg) {
      return Opacity(
        opacity: tap == null ? 0.35 : 1,
        child: InkWell(
          onTap: tap,
          customBorder: const CircleBorder(),
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: border),
            ),
            child: Icon(icon, size: 16, color: fg),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        round(LucideIcons.minus, qty > 1 ? () => onChanged(qty - 1) : null, scheme.outline,
            scheme.onSurface),
        SizedBox(
          width: 24,
          child: Text('$qty',
              textAlign: TextAlign.center, style: sheetT(18, FontWeight.w800, scheme.onSurface)),
        ),
        round(LucideIcons.plus, () => onChanged(qty + 1), AppColors.primary, AppColors.primary),
      ],
    );
  }
}

class SheetPrimaryButton extends StatelessWidget {
  const SheetPrimaryButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.fontSize = 15,
    this.height = 52,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final double fontSize;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: Material(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: height,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: Colors.white),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sheetT(fontSize, FontWeight.w800, Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Base de producto combinable (Micheladas) ──────────────────────────────────

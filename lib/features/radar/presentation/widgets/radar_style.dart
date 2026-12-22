import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/theme/app_colors.dart';
import '../../../orders/domain/entities/order_item_entity.dart';

// Piezas compartidas por las tres vistas de El Radar (components/radar/* de la PWA).

/// Color de urgencia (`urgencyColor` de la PWA).
Color radarUrgencyColor(RadarUrgency u) => switch (u) {
      RadarUrgency.critical => const Color(0xFFEF4444),
      RadarUrgency.warning => const Color(0xFFD97706),
      RadarUrgency.normal => const Color(0xFF059669),
    };

/// Color según minutos transcurridos (encabezado de mesa).
Color radarMinutesColor(int minutes) => minutes >= 10
    ? const Color(0xFFEF4444)
    : minutes >= 5
        ? const Color(0xFFD97706)
        : const Color(0xFF059669);

/// Etiqueta de una línea: `Nombre · M3` o `Mesa 3` (`tableInline` de la PWA).
String radarTableInline(int tableNumber, String? apodo) {
  final a = apodo?.trim();
  return (a != null && a.isNotEmpty) ? '$a · M$tableNumber' : 'Mesa $tableNumber';
}

TextStyle radarText(
  double size,
  FontWeight weight,
  Color color, {
  double? height,
  bool italic = false,
  double? spacing,
}) =>
    TextStyle(
      fontFamily: 'Nunito',
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height ?? 1.4,
      letterSpacing: spacing,
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
    );

/// Fondo de tarjeta con tinte de urgencia sobre el fondo de la página.
Color radarTintedBackground(BuildContext context, Color tint, double alpha) => Color.alphaBlend(
      tint.withValues(alpha: alpha),
      Theme.of(context).scaffoldBackgroundColor,
    );

/// Botón verde ancho de 44 px ("Completar Todo", "Entregar todo").
class RadarWideButton extends StatelessWidget {
  const RadarWideButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.statusGreen,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: 44,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(LucideIcons.checkCheck, size: 18, color: Colors.white),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: radarText(14, FontWeight.w800, Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pastilla de minutos (`8m`) con el color de urgencia.
class RadarMinutesPill extends StatelessWidget {
  const RadarMinutesPill({
    super.key,
    required this.text,
    required this.color,
    this.radius = 4,
    this.padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    this.bordered = false,
  });

  final String text;
  final Color color;
  final double radius;
  final EdgeInsets padding;
  final bool bordered;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color.withValues(alpha: bordered ? 0.094 : 0.094),
        borderRadius: BorderRadius.circular(radius),
        border: bordered ? Border.all(color: color.withValues(alpha: 0.4)) : null,
      ),
      child: Text(text, style: radarText(11, FontWeight.w900, color)),
    );
  }
}

/// Round 32 px outlined button of the calculator stepper (− / +).
class RadarRoundButton extends StatelessWidget {
  const RadarRoundButton({super.key, required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: label,
      child: Opacity(
        opacity: onTap == null ? 0.35 : 1,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: scheme.outline),
            ),
            child: Icon(icon, size: 15, color: scheme.onSurface),
          ),
        ),
      ),
    );
  }
}

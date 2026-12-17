import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../theme/app_colors.dart';

/// Botón flotante de la PWA: pastilla de 50 px abajo a la derecha, radio 14,
/// primario, texto blanco 14 extrabold.
///
/// Se coloca dentro de un `Stack` que ocupe la pantalla.
class PwaFab extends StatelessWidget {
  const PwaFab(
      {super.key, required this.label, required this.onPressed, this.icon = LucideIcons.plus});

  final String label;
  final VoidCallback onPressed;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final bottom = 20 + MediaQuery.of(context).padding.bottom;
    return Positioned(
      right: 16,
      bottom: bottom,
      child: Material(
        color: AppColors.primary,
        elevation: 6,
        shadowColor: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: const TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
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

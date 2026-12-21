import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../dashboard/presentation/providers/dashboard_providers.dart';

class InicioThumbZoneActions extends ConsumerWidget {
  const InicioThumbZoneActions({
    super.key,
    required this.isDark,
    required this.onNewTable,
  });

  final bool isDark;
  final VoidCallback onNewTable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingTransfers = ref.watch(pendingTransfersProvider).length;
    final surface = Theme.of(context).colorScheme.surface;
    final plain = [surface, surface];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ACCIONES PRINCIPALES (PULGAR)',
          style: AppTextStyles.statusBadge.copyWith(
            color: isDark ? AppColors.darkOnSurfaceVariant : AppColors.lightOnSurfaceVariant,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: AppDimensions.space12),

        // ── 1. NUEVA MESA ─────────────────────────────────────────────
        InicioThumbZoneHeroButton(
          title: 'NUEVA MESA',
          subtitle: 'Asignar mesa y abrir comanda al instante',
          icon: LucideIcons.circlePlus,
          gradient: const [AppColors.primary, AppColors.primaryDark],
          onTap: onNewTable,
        ),
        const SizedBox(height: AppDimensions.space12),

        // ── 2. CÁMARA (ancho completo) ────────────────────────────────
        InicioThumbZoneTile(
          title: 'CÁMARA',
          subtitle: 'Comprobante suelto',
          icon: LucideIcons.camera,
          badgeText: '⚡ Suelta',
          badgeColor: Colors.black26,
          gradient: const [Color(0xFF0288D1), Color(0xFF01579B)],
          onTap: () => context.push('/transferencias/captura-suelta'),
        ),
        const SizedBox(height: AppDimensions.space16),

        // ── 3. GRID SECUNDARIO ────────────────────────────────────────
        // Mesas, Pedidos y Cierre ya están en la barra de abajo.
        Row(
          children: [
            Expanded(
              child: InicioActionCard(
                icon: LucideIcons.badgeCheck,
                title: pendingTransfers > 0 ? 'Legalizar ($pendingTransfers)' : 'Legalizar',
                subtitle: 'Transferencias en caja',
                gradient:
                    pendingTransfers > 0 ? const [Color(0xFFE65100), Color(0xFFBF360C)] : plain,
                textColor:
                    pendingTransfers > 0 ? Colors.white : Theme.of(context).colorScheme.onSurface,
                iconColor: pendingTransfers > 0 ? Colors.white : AppColors.primary,
                onTap: () => context.push('/legalizacion'),
              ),
            ),
            const SizedBox(width: AppDimensions.space12),
            Expanded(
              child: InicioActionCard(
                icon: LucideIcons.utensils,
                title: 'Menú',
                subtitle: 'Productos y precios',
                gradient: plain,
                onTap: () => context.push('/products'),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppDimensions.space12),
        Row(
          children: [
            Expanded(
              child: InicioActionCard(
                icon: LucideIcons.image,
                title: 'Comprobantes',
                subtitle: 'Fotos guardadas',
                gradient: plain,
                onTap: () => context.push('/comprobantes'),
              ),
            ),
            const SizedBox(width: AppDimensions.space12),
            Expanded(
              child: InicioActionCard(
                icon: LucideIcons.history,
                title: 'Historial',
                subtitle: 'Turnos anteriores',
                gradient: plain,
                onTap: () => context.push('/cierre/historial'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ── Botón Héroe Amplio (Thumb Zone) ───────────────────────────────────────────

class InicioThumbZoneHeroButton extends StatelessWidget {
  const InicioThumbZoneHeroButton({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.gradient,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final List<Color> gradient;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 68,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
        boxShadow: [
          BoxShadow(
            color: gradient.first.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.mediumImpact();
            onTap();
          },
          borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              children: [
                Icon(icon, color: Colors.white, size: 30),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppTextStyles.labelLarge.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  LucideIcons.chevronRight,
                  color: Colors.white70,
                  size: 16,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Tile Mediano Amplio (Thumb Zone) ──────────────────────────────────────────

class InicioThumbZoneTile extends StatelessWidget {
  const InicioThumbZoneTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.gradient,
    required this.onTap,
    this.badgeText,
    this.badgeColor,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final List<Color> gradient;
  final VoidCallback onTap;
  final String? badgeText;
  final Color? badgeColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 68,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
        boxShadow: [
          BoxShadow(
            color: gradient.first.withValues(alpha: 0.3),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Icon(icon, color: Colors.white, size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              style: AppTextStyles.labelMedium.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (badgeText != null) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: badgeColor ?? Colors.white24,
                                borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                              ),
                              child: Text(
                                badgeText!,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 11,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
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

// ── Tarjeta de Acción Estándar ─────────────────────────────────────────────────

class InicioActionCard extends StatelessWidget {
  const InicioActionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.gradient,
    required this.onTap,
    this.textColor,
    this.iconColor,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final List<Color> gradient;
  final VoidCallback onTap;
  final Color? textColor;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final fg = textColor ?? Theme.of(context).colorScheme.onSurface;
    final iconFg = iconColor ?? (textColor != null ? fg : AppColors.primary);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppDimensions.cardBorderRadius),
        border: Border.all(color: Theme.of(context).colorScheme.outline),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          borderRadius: BorderRadius.circular(AppDimensions.cardBorderRadius),
          child: Padding(
            padding: const EdgeInsets.all(AppDimensions.space12),
            child: Row(
              children: [
                Icon(icon, color: iconFg, size: 24),
                const SizedBox(width: AppDimensions.space10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppTextStyles.labelMedium.copyWith(
                          color: fg,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: textColor != null
                              ? fg.withValues(alpha: 0.75)
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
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

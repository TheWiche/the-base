import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/theme/app_colors.dart';
import 'table_style.dart';
import 'tables_buttons.dart';

class TablesCenteredState extends StatelessWidget {
  const TablesCenteredState({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.titleColor,
    required this.message,
    required this.button,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final Color titleColor;
  final String message;
  final Widget button;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 64),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 68, color: iconColor),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: tablesNunito(
                size: 20,
                weight: FontWeight.w800,
                height: 1.4,
                color: titleColor,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: tablesNunito(
                size: 15,
                height: 1.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            button,
          ],
        ),
      ),
    );
  }
}

class TablesEmptyState extends StatelessWidget {
  const TablesEmptyState({super.key, required this.onNewTable});

  final VoidCallback onNewTable;

  @override
  Widget build(BuildContext context) {
    return TablesCenteredState(
      icon: LucideIcons.utensilsCrossed,
      iconColor: AppColors.primary.withValues(alpha: 0.3),
      title: 'Sin mesas activas',
      titleColor: AppColors.primary,
      message: 'Abre una nueva mesa cuando lleguen clientes.',
      button: TablesPrimaryActionButton(
        icon: LucideIcons.plus,
        label: 'ABRIR PRIMERA MESA',
        onTap: onNewTable,
      ),
    );
  }
}

class TablesNoShiftState extends StatelessWidget {
  const TablesNoShiftState({super.key});

  @override
  Widget build(BuildContext context) {
    return TablesCenteredState(
      icon: LucideIcons.lock,
      iconColor: AppColors.primary.withValues(alpha: 0.5),
      title: 'Turno no iniciado',
      titleColor: AppColors.statusOrange,
      message: 'Debes iniciar el turno con tu base para operar.',
      button: TablesPrimaryActionButton(
        icon: LucideIcons.play,
        label: 'Iniciar Turno con Base Inicial',
        onTap: () => context.go('/'),
      ),
    );
  }
}

class TablesErrorBody extends StatelessWidget {
  const TablesErrorBody({super.key, required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'Error cargando mesas: $error',
          style: tablesNunito(size: 14, color: AppColors.statusRed),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

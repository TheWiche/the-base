import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/database/isar_service.dart';
import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/settings/bar_settings_provider.dart';
import '../../../../core/settings/financial_settings_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/master_ticket_view.dart';
import '../../../../core/widgets/receipt_widgets.dart';

/// Pantalla de Ajustes — estilo tiquete: nombre del bar, base inicial y paso
/// de incremento/decremento configurables, y tema.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final barName = ref.watch(barNameProvider);
    final themeMode = ref.watch(themeModeProvider);
    final financial = ref.watch(financialSettingsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: Text('Configuración', style: AppTextStyles.headlineSmall)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          // ── Ficha del negocio (papel) ──────────────────────────────
          MasterTicketView(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  barName.toUpperCase(),
                  style: AppTextStyles.receiptTitle
                      .copyWith(color: Theme.of(context).colorScheme.onSurface),
                  textAlign: TextAlign.center,
                ),
                Text(
                  'Encabeza tus tiquetes y facturas',
                  style: AppTextStyles.receiptSmall
                      .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  textAlign: TextAlign.center,
                ),
                const DashedDivider(padding: EdgeInsets.symmetric(vertical: 10)),
                _PaperActionRow(
                  icon: LucideIcons.store,
                  label: 'Nombre del bar',
                  value: barName,
                  onTap: () => _editBarName(context, ref, barName),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── Base financiera ─────────────────────────────────────────
          const _SectionLabel('BASE Y TURNO'),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(LucideIcons.piggyBank, color: AppColors.primary),
                  title: Text('Base inicial del turno', style: AppTextStyles.titleMedium),
                  subtitle: Text(financial.baseAmount.toCop, style: AppTextStyles.mono),
                  trailing: const Icon(LucideIcons.pen, size: 18),
                  onTap: () => _editAmount(
                    context,
                    ref,
                    title: 'Base inicial',
                    current: financial.baseAmount,
                    onSave: (v) {
                      ref.read(financialSettingsProvider.notifier).setBaseAmount(v);
                      AppToast.success(context, 'Base inicial: ${v.toCop}');
                    },
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(LucideIcons.trendingUp, color: AppColors.primary),
                  title: Text('Paso de incremento/reducción', style: AppTextStyles.titleMedium),
                  subtitle: Text('±${financial.incrementStep.toCop} por solicitud',
                      style: AppTextStyles.mono),
                  trailing: const Icon(LucideIcons.pen, size: 18),
                  onTap: () => _editAmount(
                    context,
                    ref,
                    title: 'Paso de incremento',
                    current: financial.incrementStep,
                    onSave: (v) {
                      ref.read(financialSettingsProvider.notifier).setIncrementStep(v);
                      AppToast.success(context, 'Paso actualizado: ±${v.toCop}');
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── Apariencia ──────────────────────────────────────────────
          const _SectionLabel('APARIENCIA'),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                for (final mode in ThemeMode.values)
                  RadioListTile<ThemeMode>(
                    value: mode,
                    groupValue: themeMode,
                    activeColor: AppColors.primary,
                    secondary: Icon(mode.icon, color: AppColors.primary),
                    title: Text(mode.label, style: AppTextStyles.bodyMedium),
                    onChanged: (v) => ref.read(themeModeProvider.notifier).setMode(v!),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── Mantenimiento y Caché ──────────────────────────────────
          const _SectionLabel('MANTENIMIENTO Y CACHÉ'),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(LucideIcons.brush, color: AppColors.statusRed),
                  title: Text(
                    'Purgar historial y caché de pruebas',
                    style: AppTextStyles.titleMedium.copyWith(color: AppColors.statusRed),
                  ),
                  subtitle: Text(
                    'Elimina turnos antiguos y mesas de prueba en Isar dejando el historial en blanco.',
                    style: AppTextStyles.bodySmall,
                  ),
                  trailing: const Icon(LucideIcons.chevronRight),
                  onTap: () => _confirmPurgeHistory(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
              'The Base — Billetera del Mesero',
              style: AppTextStyles.bodySmall.copyWith(
                color: isDark ? AppColors.darkOnSurfaceVariant : AppColors.lightOnSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editBarName(BuildContext context, WidgetRef ref, String current) async {
    final ctrl = TextEditingController(text: current);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nombre del bar'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            hintText: 'MI BAR',
            helperText: 'Aparece en el encabezado de los tiquetes',
          ),
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result != null) {
      ref.read(barNameProvider.notifier).setName(result);
    }
  }

  Future<void> _editAmount(
    BuildContext context,
    WidgetRef ref, {
    required String title,
    required int current,
    required void Function(int) onSave,
  }) async {
    final ctrl = TextEditingController(text: current.toString());
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(prefixText: '\$ '),
          onSubmitted: (v) => Navigator.of(ctx).pop(int.tryParse(v)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(int.tryParse(ctrl.text)),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result != null && result > 0) onSave(result);
  }

  Future<void> _confirmPurgeHistory(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(LucideIcons.trash2, color: AppColors.statusRed, size: 36),
        title: const Text('¿Purgar historial y caché?'),
        content: const Text(
          'Se eliminarán todos los turnos del historial, mesas y cobros acumulados '
          'en la base de datos local (Isar) para reiniciar en blanco.\n\n'
          'Los productos del menú se mantendrán.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.statusRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Purgar Datos'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        await IsarService.purgeShiftHistoryAndOperationalData();
        if (context.mounted) {
          AppToast.success(context, '🧹 Historial y turnos purgados correctamente.');
        }
      } catch (e) {
        if (context.mounted) {
          AppToast.error(context, 'Error al purgar: $e');
        }
      }
    }
  }
}

class _PaperActionRow extends StatelessWidget {
  const _PaperActionRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.primaryDark),
            const SizedBox(width: 8),
            Expanded(
              child: Text(label,
                  style: AppTextStyles.receiptBody
                      .copyWith(color: Theme.of(context).colorScheme.onSurface)),
            ),
            Text(value,
                style: AppTextStyles.receiptBodyBold
                    .copyWith(color: Theme.of(context).colorScheme.onSurface)),
            const SizedBox(width: 6),
            Icon(LucideIcons.pen, size: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        label,
        style: AppTextStyles.statusBadge.copyWith(color: AppColors.primary),
      ),
    );
  }
}

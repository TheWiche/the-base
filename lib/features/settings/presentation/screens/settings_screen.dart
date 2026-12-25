import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/database/isar_service.dart';
import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/settings/bar_settings_provider.dart';
import '../../../../core/settings/financial_settings_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/master_ticket_view.dart';
import '../../../../core/widgets/pwa_page_header.dart';
import '../../../../core/widgets/receipt_widgets.dart';
import '../../../bar_link/presentation/widgets/bar_link_section.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../providers/app_info_provider.dart';
import '../widgets/settings_dialogs.dart';
import '../widgets/settings_section.dart';
import '../widgets/settings_updates.dart';

const _themeOrder = [ThemeMode.light, ThemeMode.dark, ThemeMode.system];

/// Configuración (`SettingsScreen` de la PWA): identidad del bar, base y paso,
/// apariencia, versión de la app y mantenimiento.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _editBarName(BuildContext context, WidgetRef ref, String current) async {
    final name = await showBarNameDialog(context, current);
    if (name == null || !context.mounted) return;
    ref.read(barNameProvider.notifier).setName(name);
    HapticFeedback.lightImpact();
  }

  Future<void> _editBase(BuildContext context, WidgetRef ref, int current) async {
    final value = await showAmountDialog(
      context,
      title: 'Base inicial del turno',
      current: current,
    );
    if (value == null || !context.mounted) return;
    ref.read(financialSettingsProvider.notifier).setBaseAmount(value);
    HapticFeedback.lightImpact();
  }

  Future<void> _editStep(BuildContext context, WidgetRef ref, int current) async {
    final value = await showAmountDialog(
      context,
      title: 'Paso de incremento / reducción',
      current: current,
    );
    if (value == null || !context.mounted) return;
    ref.read(financialSettingsProvider.notifier).setIncrementStep(value);
    HapticFeedback.lightImpact();
  }

  Future<void> _purge(WidgetRef ref, bool resetCatalog) async {
    await IsarService.purgeShiftHistoryAndOperationalData(includeProducts: resetCatalog);
    if (resetCatalog) {
      await ref.read(productRepositoryProvider).seedIfEmpty();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final barName = ref.watch(barNameProvider);
    final themeMode = ref.watch(themeModeProvider);
    final financial = ref.watch(financialSettingsProvider);
    final info = ref.watch(appInfoProvider).valueOrNull;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: Column(
        children: [
          PwaPageHeader(
            title: 'Configuración',
            subtitle: 'Preferencias y mantenimiento',
            onBack: () => context.canPop() ? context.pop() : context.go('/'),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 112),
              children: [
                _BarTicket(
                  barName: barName,
                  onEdit: () => _editBarName(context, ref, barName),
                ),
                const SizedBox(height: 20),
                SettingsSection(
                  icon: LucideIcons.wallet,
                  title: 'BASE Y TURNO',
                  child: Column(
                    children: [
                      SettingsValueRow(
                        title: 'Base inicial del turno',
                        subtitle: 'Monto por defecto al iniciar jornada',
                        value: financial.baseAmount.toCop,
                        onTap: () => _editBase(context, ref, financial.baseAmount),
                      ),
                      Divider(height: 1, color: scheme.outline),
                      SettingsValueRow(
                        title: 'Paso de incremento / reducción',
                        subtitle: 'Botón rápido en Billetera',
                        value: financial.incrementStep.toCop,
                        onTap: () => _editStep(context, ref, financial.incrementStep),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SettingsSection(
                  icon: LucideIcons.palette,
                  title: 'APARIENCIA',
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: PillToggle(
                      options: const ['Claro', 'Oscuro', 'Sistema'],
                      selectedIndex: _themeOrder.indexOf(themeMode).clamp(0, 2),
                      onChanged: (i) =>
                          ref.read(themeModeProvider.notifier).setMode(_themeOrder[i]),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const BarLinkSection(),
                const SizedBox(height: 20),
                const CatalogSection(),
                const SizedBox(height: 20),
                AppUpdateSection(installedVersion: info?.version),
                const SizedBox(height: 20),
                SettingsSection(
                  icon: LucideIcons.info,
                  title: 'ACERCA DE LA APP',
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        _InfoRow(
                          label: 'Versión',
                          value: info == null ? '—' : 'v${info.version}',
                        ),
                        const SizedBox(height: 4),
                        _InfoRow(label: 'Compilación', value: info?.buildNumber ?? '—'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                SettingsSection(
                  icon: LucideIcons.trash2,
                  title: 'MANTENIMIENTO Y CACHÉ',
                  color: AppColors.statusRed,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      height: 44,
                      child: OutlinedButton.icon(
                        onPressed: () => showPurgeDialog(
                          context,
                          onConfirm: (reset) => _purge(ref, reset),
                        ),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: AppColors.statusRed.withValues(alpha: 0.1),
                          foregroundColor: AppColors.statusRed,
                          side: const BorderSide(color: AppColors.statusRed),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(LucideIcons.trash2, size: 16),
                        label: const Text(
                          'Purgar historial y caché de pruebas',
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'The Base · v${info?.version ?? '—'} · Funciona sin conexión',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'SpaceMono',
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BarTicket extends StatelessWidget {
  const _BarTicket({required this.barName, required this.onEdit});

  final String barName;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final soft = scheme.onSurfaceVariant;
    return MasterTicketView(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ESTABLECIMIENTO',
                        style: TextStyle(
                          fontFamily: 'SpaceMono',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.5,
                          color: soft,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        barName.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'SpaceMono',
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.5,
                          color: scheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                InkWell(
                  onTap: onEdit,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: scheme.outline),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.pen, size: 14, color: AppColors.primary),
                        SizedBox(width: 6),
                        Text(
                          'Editar',
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const DashedDivider(),
            Text(
              'Este encabezado aparece en todos los recibos térmicos, facturas e informes.',
              style: TextStyle(fontFamily: 'SpaceMono', fontSize: 11, color: soft),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 13.5,
            color: scheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontFamily: 'SpaceMono',
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: scheme.onSurface,
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/pwa_formatters.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/thousands_dots_formatter.dart';
import '../../../orders/presentation/providers/order_providers.dart';
import '../providers/tip_providers.dart';
import 'tips_card.dart' show tipsText;

const kQuickTipAmounts = [1000, 2000, 5000, 10000];

/// Anota una propina (monto rápido u otro valor, con mesa opcional) y deja ver o
/// borrar la lista (`TipsSheet` de la PWA).
class TipsSheet extends ConsumerStatefulWidget {
  const TipsSheet({super.key});

  @override
  ConsumerState<TipsSheet> createState() => _TipsSheetState();
}

class _TipsSheetState extends ConsumerState<TipsSheet> {
  final _custom = TextEditingController();
  int? _tableId;
  bool _showCustom = false;

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  Future<void> _add(int amount) async {
    if (amount <= 0) return;
    try {
      await ref.read(tipRepositoryProvider).addTip(amount: amount, tableSessionId: _tableId);
      HapticFeedback.lightImpact();
      if (!mounted) return;
      setState(() {
        _custom.clear();
        _showCustom = false;
      });
    } catch (e) {
      if (mounted) AppToast.error(context, '$e');
    }
  }

  Future<void> _remove(int id, int amount) async {
    final repo = ref.read(tipRepositoryProvider);
    try {
      await repo.deleteTip(id);
      if (!mounted) return;
      AppToast.show(
        context,
        'Propina de ${amount.toCop} eliminada',
        type: AppToastType.info,
        actionLabel: 'Deshacer',
        onAction: () => repo.addTip(amount: amount),
      );
    } catch (e) {
      if (mounted) AppToast.error(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tips = ref.watch(tipsProvider).valueOrNull ?? const [];
    final total = ref.watch(tipsTotalProvider);
    final sessions = ref.watch(activeSessionsProvider).valueOrNull ?? const [];
    final customAmount = parseDigits(_custom.text);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Propinas del turno',
                      style: tipsText(18, FontWeight.w800, scheme.onSurface),
                    ),
                    Text(
                      'Total ${total.toCop} · solo es un registro, no cambia tu base ni tu efectivo.',
                      style: tipsText(13, FontWeight.w600, scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: () => Navigator.of(context).pop(),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(LucideIcons.x, size: 20, color: scheme.onSurface),
                ),
              ),
            ],
          ),
          if (sessions.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'MESA (OPCIONAL)',
              style: tipsText(11, FontWeight.w900, scheme.onSurfaceVariant, spacing: 1),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _TableChip(
                  label: 'Ninguna',
                  active: _tableId == null,
                  onTap: () => setState(() => _tableId = null),
                ),
                for (final s in sessions)
                  _TableChip(
                    label: 'Mesa ${s.tableNumber}',
                    active: _tableId == s.id,
                    onTap: () => setState(() => _tableId = s.id),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              for (final amount in kQuickTipAmounts.take(3)) ...[
                Expanded(child: _QuickButton(amount: amount, onTap: () => _add(amount))),
                if (amount != kQuickTipAmounts[2]) const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                  child: _QuickButton(
                      amount: kQuickTipAmounts[3], onTap: () => _add(kQuickTipAmounts[3]))),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(() => _showCustom = !_showCustom),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    foregroundColor: AppColors.statusGreen,
                    side: const BorderSide(color: AppColors.statusGreen),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(
                    'Otro valor',
                    style: tipsText(14, FontWeight.w800, AppColors.statusGreen),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Spacer(),
            ],
          ),
          if (_showCustom) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: scheme.outline),
                    ),
                    child: TextField(
                      controller: _custom,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: [ThousandsDotsInputFormatter()],
                      onChanged: (_) => setState(() {}),
                      style: tipsText(16, FontWeight.w700, scheme.onSurface),
                      cursorColor: AppColors.primary,
                      decoration: InputDecoration(
                        isCollapsed: true,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        hintText: 'Valor de la propina',
                        hintStyle: tipsText(
                          16,
                          FontWeight.w700,
                          scheme.onSurfaceVariant.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Opacity(
                  opacity: customAmount > 0 ? 1 : 0.4,
                  child: Material(
                    color: AppColors.statusGreen,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      onTap: customAmount > 0 ? () => _add(customAmount) : null,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        alignment: Alignment.center,
                        child: Text('Guardar', style: tipsText(14, FontWeight.w800, Colors.white)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (tips.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final tip in tips)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: scheme.outline)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tip.amount.toCop,
                            style: tipsText(15, FontWeight.w900, scheme.onSurface),
                          ),
                          Text(
                            '${formatTimeHHmm(tip.createdAt)}'
                            '${tip.tableNumber != null ? ' · Mesa ${tip.tableNumber}' : ''}',
                            style: tipsText(12, FontWeight.w400, scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Eliminar propina',
                      onPressed: () => _remove(tip.id, tip.amount),
                      icon: const Icon(LucideIcons.trash2, size: 18, color: AppColors.statusRed),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _TableChip extends StatelessWidget {
  const _TableChip({required this.label, required this.active, required this.onTap});

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: active ? AppColors.primary : scheme.surfaceContainerLow,
      shape: StadiumBorder(side: BorderSide(color: active ? AppColors.primary : scheme.outline)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          child: Text(
            label,
            style: tipsText(13, FontWeight.w700, active ? Colors.white : scheme.onSurface),
          ),
        ),
      ),
    );
  }
}

class _QuickButton extends StatelessWidget {
  const _QuickButton({required this.amount, required this.onTap});

  final int amount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.statusGreen,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 48,
          alignment: Alignment.center,
          child: Text(
            '+${formatThousandsDots('$amount')}',
            style: tipsText(14, FontWeight.w800, Colors.white),
          ),
        ),
      ),
    );
  }
}

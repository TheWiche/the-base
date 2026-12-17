import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../domain/entities/base_transaction_entity.dart';
import '../../domain/entities/wallet_summary.dart';

class WalletLiquorSettlementResult {
  const WalletLiquorSettlementResult({
    required this.amount,
    this.note,
  });

  final int amount;
  final String? note;
}

class WalletSettleLiquorSheet extends StatefulWidget {
  const WalletSettleLiquorSheet({super.key, required this.summary});

  final WalletSummary summary;

  @override
  State<WalletSettleLiquorSheet> createState() => WalletSettleLiquorSheetState();
}

class WalletSettleLiquorSheetState extends State<WalletSettleLiquorSheet> {
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  int _amount = 0;
  int? _selectedTxId;

  static final _timeFormat = DateFormat('hh:mm a', 'es_CO');

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController();
    _noteController = TextEditingController();

    final liquorTxs = widget.summary.transactions
        .where((t) => t.type == TransactionType.liquorAdjustment)
        .toList();

    if (liquorTxs.length == 1) {
      final first = liquorTxs.first;
      _selectedTxId = first.id;
      final autoAmt = first.amount > widget.summary.totalLiquorDebt
          ? widget.summary.totalLiquorDebt
          : first.amount;
      _amount = autoAmt;
      _amountController.text = autoAmt.toString();
      _noteController.text = 'Pago en caja: ${first.note ?? "Botella"}';
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _selectBottle(BaseTransactionEntity tx) {
    setState(() {
      _selectedTxId = tx.id;
      final targetAmount =
          tx.amount > widget.summary.totalLiquorDebt ? widget.summary.totalLiquorDebt : tx.amount;
      _amount = targetAmount;
      _amountController.text = targetAmount.toString();
      _noteController.text = 'Pago en caja: ${tx.note ?? "Botella"}';
    });
  }

  void _setAmount(int val) {
    setState(() {
      _selectedTxId = null;
      _amount = val;
      _amountController.text = val > 0 ? val.toString() : '';
      if (_noteController.text.isEmpty) {
        _noteController.text = 'Abono licor en caja';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final maxAllowed = widget.summary.totalLiquorDebt;
    final isValid = _amount > 0 && _amount <= maxAllowed;
    final isExceeded = _amount > maxAllowed;

    final liquorTxs = widget.summary.transactions
        .where((t) => t.type == TransactionType.liquorAdjustment)
        .toList();

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppDimensions.modalRadius),
        ),
        border: Border(
          top: BorderSide(color: Theme.of(context).colorScheme.outline, width: 1.0),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        AppDimensions.pagePaddingH,
        AppDimensions.space16,
        AppDimensions.pagePaddingH,
        AppDimensions.pagePaddingH + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Handle
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppDimensions.space16),

              // Title Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppDimensions.space8),
                    decoration: BoxDecoration(
                      color: AppColors.statusPurple.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      LucideIcons.wine,
                      color: AppColors.statusPurple,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: AppDimensions.space12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pagar Botella en Caja',
                          style: AppTextStyles.titleLarge
                              .copyWith(color: Theme.of(context).colorScheme.onSurface),
                        ),
                        Text(
                          'Deuda de licor pendiente: ${maxAllowed.toCop}',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(LucideIcons.x, color: Theme.of(context).colorScheme.onSurface),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AppDimensions.space16),

              // Quick pay-all button chip
              Row(
                children: [
                  ActionChip(
                    avatar: const Icon(
                      LucideIcons.zap,
                      size: 16,
                      color: AppColors.statusPurple,
                    ),
                    label: Text('Liquidar Todo (${maxAllowed.toCop})'),
                    backgroundColor: Theme.of(context).colorScheme.surfaceContainerLowest,
                    side: BorderSide(
                      color: AppColors.statusPurple.withValues(alpha: 0.4),
                    ),
                    labelStyle: AppTextStyles.labelMedium.copyWith(
                      color: AppColors.statusPurple,
                      fontWeight: FontWeight.bold,
                    ),
                    onPressed: () => _setAmount(maxAllowed),
                  ),
                ],
              ),
              const SizedBox(height: AppDimensions.space16),

              // List of bottles charged (if any)
              if (liquorTxs.isNotEmpty) ...[
                Text(
                  'Selecciona una botella de la lista:',
                  style: AppTextStyles.labelMedium.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppDimensions.space8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 180),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: liquorTxs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final tx = liquorTxs[index];
                      final isSelected = _selectedTxId == tx.id;
                      final timeStr = _timeFormat.format(tx.timestamp);

                      return InkWell(
                        onTap: () => _selectBottle(tx),
                        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppDimensions.space12,
                            vertical: AppDimensions.space10,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppColors.statusPurple.withValues(alpha: 0.12)
                                : Theme.of(context).colorScheme.surfaceContainerLowest,
                            borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                            border: Border.all(
                              color: isSelected
                                  ? AppColors.statusPurple
                                  : Theme.of(context).colorScheme.outline,
                              width: isSelected ? 2 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isSelected ? LucideIcons.circleCheck : LucideIcons.circle,
                                color: isSelected
                                    ? AppColors.statusPurple
                                    : Theme.of(context).colorScheme.onSurfaceVariant,
                                size: 20,
                              ),
                              const SizedBox(width: AppDimensions.space10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tx.note ?? 'Botella de licor',
                                      style: AppTextStyles.titleSmall.copyWith(
                                        color: Theme.of(context).colorScheme.onSurface,
                                        fontWeight:
                                            isSelected ? FontWeight.bold : FontWeight.normal,
                                      ),
                                    ),
                                    Text(
                                      timeStr,
                                      style: AppTextStyles.labelSmall.copyWith(
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                tx.amount.toCop,
                                style: AppTextStyles.receiptTotal.copyWith(
                                  fontSize: 16,
                                  color: AppColors.statusPurple,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: AppDimensions.space16),
              ],

              // Custom amount input
              Text(
                'Monto a pagar en caja (COP)',
                style: AppTextStyles.labelMedium.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppDimensions.space8),
              TextField(
                controller: _amountController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  prefixText: '\$ ',
                  prefixStyle: AppTextStyles.headlineSmall.copyWith(
                    color: AppColors.statusPurple,
                  ),
                  hintText: '0',
                  suffixIcon: _amountController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(LucideIcons.x),
                          onPressed: () {
                            _amountController.clear();
                            setState(() {
                              _amount = 0;
                              _selectedTxId = null;
                            });
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surfaceContainerLowest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                    borderSide: BorderSide(color: Theme.of(context).colorScheme.outline),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                    borderSide: BorderSide(color: Theme.of(context).colorScheme.outline),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                    borderSide: const BorderSide(color: AppColors.statusPurple, width: 1.5),
                  ),
                  errorText: isExceeded ? 'No puedes liquidar más de ${maxAllowed.toCop}' : null,
                ),
                style: AppTextStyles.headlineSmall.copyWith(
                  color: AppColors.statusPurple,
                  fontWeight: FontWeight.bold,
                ),
                onChanged: (val) {
                  setState(() {
                    _amount = int.tryParse(val) ?? 0;
                    _selectedTxId = null;
                  });
                },
              ),
              const SizedBox(height: AppDimensions.space12),

              // Note / concept
              TextField(
                controller: _noteController,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: 'Concepto / Detalle (opcional)',
                  labelStyle: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  hintText: 'Ej. Pago Aguardiente en caja',
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surfaceContainerLowest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                    borderSide: BorderSide(color: Theme.of(context).colorScheme.outline),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                    borderSide: BorderSide(color: Theme.of(context).colorScheme.outline),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                    borderSide: const BorderSide(color: AppColors.statusPurple, width: 1.5),
                  ),
                  prefixIcon: const Icon(LucideIcons.fileText),
                ),
              ),
              const SizedBox(height: AppDimensions.space12),

              // Summary calculation
              if (!isExceeded && isValid)
                Container(
                  padding: const EdgeInsets.all(AppDimensions.space12),
                  decoration: BoxDecoration(
                    color: AppColors.statusPurple.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                    border: Border.all(
                      color: AppColors.statusPurple.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Deuda restante:',
                        style: AppTextStyles.bodyMedium
                            .copyWith(color: Theme.of(context).colorScheme.onSurface),
                      ),
                      Text(
                        (maxAllowed - _amount).toCop,
                        style: AppTextStyles.titleMedium.copyWith(
                          color: AppColors.statusPurple,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: AppDimensions.space20),

              // Confirmation button
              SizedBox(
                height: AppDimensions.buttonHeightMd,
                child: FilledButton.icon(
                  onPressed: isValid
                      ? () {
                          HapticFeedback.mediumImpact();
                          final noteText = _noteController.text.trim();
                          Navigator.of(context).pop(
                            WalletLiquorSettlementResult(
                              amount: _amount,
                              note: noteText.isEmpty ? 'Pago de licor en caja' : noteText,
                            ),
                          );
                        }
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.statusPurple,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                    ),
                  ),
                  icon: const Icon(LucideIcons.banknote),
                  label: Text(
                    isValid
                        ? 'Registrar Pago en Caja (${_amount.toCop})'
                        : 'Ingresa un monto válido',
                    style: AppTextStyles.labelLarge.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppDimensions.space8),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_text_styles.dart';

class WalletDecreaseBaseSheet extends StatefulWidget {
  const WalletDecreaseBaseSheet({super.key, required this.maxAllowed});

  final int maxAllowed;

  @override
  State<WalletDecreaseBaseSheet> createState() => WalletDecreaseBaseSheetState();
}

class WalletDecreaseBaseSheetState extends State<WalletDecreaseBaseSheet> {
  late final TextEditingController _controller;
  int _amount = 0;

  static const List<int> _quickAmounts = [
    100000,
    200000,
    300000,
    400000,
    500000,
  ];

  @override
  void initState() {
    super.initState();
    final initial = widget.maxAllowed >= 100000 ? 100000 : widget.maxAllowed;
    _amount = initial;
    _controller = TextEditingController(text: initial > 0 ? '$initial' : '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _selectAmount(int val) {
    setState(() {
      _amount = val;
      _controller.text = val.toString();
      _controller.selection = TextSelection.fromPosition(
        TextPosition(offset: _controller.text.length),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final isValid = _amount > 0 && _amount <= widget.maxAllowed;
    final isExceeded = _amount > widget.maxAllowed;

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
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppDimensions.space8),
                    decoration: BoxDecoration(
                      color: AppColors.statusOrange.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      LucideIcons.trendingDown,
                      color: AppColors.statusOrange,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: AppDimensions.space12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bajar Base a Caja',
                          style: AppTextStyles.titleLarge
                              .copyWith(color: Theme.of(context).colorScheme.onSurface),
                        ),
                        Text(
                          'Disponible para bajar: ${widget.maxAllowed.toCop}',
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

              // Chips rápidos ($100k, $200k, $300k, $400k, $500k)
              Text(
                'Montos rápidos',
                style: AppTextStyles.labelMedium.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppDimensions.space8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final q in _quickAmounts)
                    ActionChip(
                      label: Text('\$${q ~/ 1000}k'),
                      avatar: q == _amount ? const Icon(LucideIcons.check, size: 16) : null,
                      backgroundColor: q == _amount
                          ? AppColors.statusOrange.withValues(alpha: 0.15)
                          : Theme.of(context).colorScheme.surfaceContainerLowest,
                      side: BorderSide(
                        color: q == _amount
                            ? AppColors.statusOrange
                            : Theme.of(context).colorScheme.outline,
                        width: q == _amount ? 1.5 : 1,
                      ),
                      labelStyle: TextStyle(
                        fontWeight: q == _amount ? FontWeight.bold : FontWeight.normal,
                        color: q == _amount
                            ? AppColors.statusOrange
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                      onPressed: () => _selectAmount(q),
                    ),
                ],
              ),
              const SizedBox(height: AppDimensions.space16),

              // Campo numérico directo
              Text(
                'O escribe el valor exacto:',
                style: AppTextStyles.labelMedium.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppDimensions.space8),
              TextField(
                controller: _controller,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  prefixText: '\$ ',
                  prefixStyle: AppTextStyles.headlineSmall.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  hintText: '0',
                  suffixIcon: _controller.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(LucideIcons.x),
                          onPressed: () {
                            _controller.clear();
                            setState(() => _amount = 0);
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
                    borderSide: const BorderSide(color: AppColors.statusOrange, width: 1.5),
                  ),
                  errorText:
                      isExceeded ? 'No puedes descargar más de ${widget.maxAllowed.toCop}' : null,
                ),
                style: AppTextStyles.headlineSmall.copyWith(
                  color: AppColors.statusOrange,
                  fontWeight: FontWeight.bold,
                ),
                onChanged: (val) {
                  setState(() {
                    _amount = int.tryParse(val) ?? 0;
                  });
                },
              ),
              const SizedBox(height: AppDimensions.space8),
              if (!isExceeded && isValid)
                Text(
                  'Quedarán en base por descargar: ${(widget.maxAllowed - _amount).toCop}',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              const SizedBox(height: AppDimensions.space20),

              // Botón de confirmación
              SizedBox(
                height: AppDimensions.buttonHeightMd,
                child: FilledButton.icon(
                  onPressed: isValid
                      ? () {
                          HapticFeedback.mediumImpact();
                          Navigator.of(context).pop(_amount);
                        }
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.statusOrange,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppDimensions.buttonRadius),
                    ),
                  ),
                  icon: const Icon(LucideIcons.circleCheck),
                  label: Text(
                    isValid ? 'Confirmar Descarga (${_amount.toCop})' : 'Ingresa un monto válido',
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

// ── Settle Liquor Debt Bottom Sheet ───────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/pwa_formatters.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/pwa_dialog.dart';
import '../../../../core/widgets/pwa_dialog_actions.dart';

TextStyle _title(BuildContext context) => TextStyle(
      fontFamily: 'Nunito',
      fontSize: 17,
      fontWeight: FontWeight.w800,
      color: Theme.of(context).colorScheme.onSurface,
    );

BoxDecoration _fieldBox(BuildContext context) => BoxDecoration(
      color: Theme.of(context).scaffoldBackgroundColor,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Theme.of(context).colorScheme.outline),
    );

const _bareInput = InputDecoration(
  isCollapsed: true,
  contentPadding: EdgeInsets.zero,
  border: InputBorder.none,
  enabledBorder: InputBorder.none,
  focusedBorder: InputBorder.none,
  filled: false,
  counterText: '',
);

/// Diálogo "Nombre del establecimiento". Devuelve el nombre ya validado.
Future<String?> showBarNameDialog(BuildContext context, String current) {
  return showPwaDialog<String>(
    context: context,
    builder: (_) => _BarNameForm(initial: current),
  );
}

class _BarNameForm extends StatefulWidget {
  const _BarNameForm({required this.initial});

  final String initial;

  @override
  State<_BarNameForm> createState() => _BarNameFormState();
}

class _BarNameFormState extends State<_BarNameForm> {
  late final TextEditingController _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final clean = _controller.text.trim();
    if (clean.isEmpty) {
      AppToast.error(context, 'El nombre del establecimiento no puede estar vacío');
      return;
    }
    Navigator.of(context).pop(clean);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Nombre del establecimiento', style: _title(context)),
        const SizedBox(height: 12),
        Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: _fieldBox(context),
          alignment: Alignment.centerLeft,
          child: TextField(
            controller: _controller,
            autofocus: true,
            maxLength: 32,
            cursorColor: AppColors.primary,
            onSubmitted: (_) => _save(),
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface,
            ),
            decoration: _bareInput,
          ),
        ),
        const SizedBox(height: 16),
        PwaDialogActions(confirmLabel: 'Guardar', onConfirm: _save),
      ],
    );
  }
}

/// Diálogo de monto (base inicial / paso). Devuelve el valor en pesos.
Future<int?> showAmountDialog(
  BuildContext context, {
  required String title,
  required int current,
}) {
  return showPwaDialog<int>(
    context: context,
    builder: (_) => _AmountForm(title: title, initial: current),
  );
}

class _AmountForm extends StatefulWidget {
  const _AmountForm({required this.title, required this.initial});

  final String title;
  final int initial;

  @override
  State<_AmountForm> createState() => _AmountFormState();
}

class _AmountFormState extends State<_AmountForm> {
  late final TextEditingController _controller = TextEditingController(
    text: formatThousandsDots('${widget.initial}'),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final value = parseDigits(_controller.text);
    if (value < 1000) {
      AppToast.error(context, 'Ingresa un monto mínimo de \$ 1.000');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    const mono = TextStyle(fontFamily: 'SpaceMono', fontSize: 18, fontWeight: FontWeight.w700);
    final color = Theme.of(context).colorScheme.onSurface;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.title, style: _title(context)),
        const SizedBox(height: 12),
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: _fieldBox(context),
          child: Row(
            children: [
              Text('\$', style: mono.copyWith(color: color)),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  cursorColor: AppColors.primary,
                  inputFormatters: [_ThousandsDotsFormatter()],
                  onSubmitted: (_) => _save(),
                  style: mono.copyWith(color: color),
                  decoration: _bareInput,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        PwaDialogActions(confirmLabel: 'Guardar', onConfirm: _save),
      ],
    );
  }
}

/// Reescribe el texto con puntos de miles mientras se escribe (`1500` -> `1.500`).
class _ThousandsDotsFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = formatThousandsDots(newValue.text);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// Confirmación de purga. [onConfirm] recibe si se restaura el catálogo de
/// fábrica; el diálogo se cierra solo si termina sin error.
Future<void> showPurgeDialog(
  BuildContext context, {
  required Future<void> Function(bool resetCatalog) onConfirm,
}) {
  return showPwaDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PurgeForm(onConfirm: onConfirm),
  );
}

class _PurgeForm extends StatefulWidget {
  const _PurgeForm({required this.onConfirm});

  final Future<void> Function(bool resetCatalog) onConfirm;

  @override
  State<_PurgeForm> createState() => _PurgeFormState();
}

class _PurgeFormState extends State<_PurgeForm> {
  bool _resetCatalog = false;
  bool _purging = false;

  Future<void> _confirm() async {
    setState(() => _purging = true);
    final navigator = Navigator.of(context);
    final overlay = Overlay.of(context, rootOverlay: true);
    try {
      await widget.onConfirm(_resetCatalog);
      AppToast.successOn(overlay, 'Datos operativos y caché purgados');
      navigator.pop();
    } catch (e) {
      AppToast.errorOn(overlay, 'Error al purgar datos: $e');
      if (mounted) setState(() => _purging = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '¿Purgar historial y datos operativos?',
          style: _title(context).copyWith(color: AppColors.statusRed),
        ),
        const SizedBox(height: 8),
        Text(
          'Se eliminarán todos los turnos cerrados, mesas, pedidos y movimientos de base en este '
          'dispositivo.',
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 13.5,
            height: 1.5,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        InkWell(
          onTap: _purging ? null : () => setState(() => _resetCatalog = !_resetCatalog),
          borderRadius: BorderRadius.circular(8),
          child: Row(
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: Checkbox(
                  value: _resetCatalog,
                  onChanged: _purging ? null : (v) => setState(() => _resetCatalog = v ?? false),
                  activeColor: AppColors.primary,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  side: BorderSide(color: scheme.outline, width: 1.5),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Restaurar catálogo de productos de fábrica',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        PwaDialogActions(
          confirmLabel: _purging ? 'Purgando...' : 'Purgar todo',
          confirmColor: AppColors.statusRed,
          busy: _purging,
          onConfirm: _confirm,
          onCancel: _purging ? () {} : null,
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../../../../core/widgets/pwa_dialog.dart';
import '../../../../core/widgets/pwa_dialog_actions.dart';

/// Confirmación "¿Reabrir Mesa N?" del historial. [onConfirm] corre dentro del
/// diálogo (el botón queda en "Reabriendo..."); devuelve `true` si reabrió y
/// el diálogo se cierra, o `false` para dejarlo abierto.
Future<void> showReopenTableDialog(
  BuildContext context, {
  required int tableNumber,
  required Future<bool> Function() onConfirm,
}) {
  return showPwaDialog<void>(
    context: context,
    builder: (_) => _ReopenForm(tableNumber: tableNumber, onConfirm: onConfirm),
  );
}

class _ReopenForm extends StatefulWidget {
  const _ReopenForm({required this.tableNumber, required this.onConfirm});

  final int tableNumber;
  final Future<bool> Function() onConfirm;

  @override
  State<_ReopenForm> createState() => _ReopenFormState();
}

class _ReopenFormState extends State<_ReopenForm> {
  bool _busy = false;

  Future<void> _confirm() async {
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    final done = await widget.onConfirm();
    if (done) {
      navigator.pop();
    } else if (mounted) {
      setState(() => _busy = false);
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
          '¿Reabrir Mesa ${widget.tableNumber}?',
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'La mesa volverá a la lista de mesas activas conservando su consumo y pagos ya '
          'registrados para que puedas corregir el cobro.',
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 13.5,
            height: 1.5,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        PwaDialogActions(
          confirmLabel: _busy ? 'Reabriendo...' : 'Reabrir mesa',
          busy: _busy,
          onConfirm: _confirm,
          onCancel: _busy ? () {} : null,
        ),
      ],
    );
  }
}

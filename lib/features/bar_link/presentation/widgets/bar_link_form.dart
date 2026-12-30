import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/pwa_dialog_actions.dart';
import '../../../../core/widgets/pwa_text_field.dart';
import '../../data/bar_socket.dart';
import '../../domain/bar_link.dart';
import '../providers/bar_link_provider.dart';

TextStyle _text(double size, FontWeight weight, Color? color) =>
    TextStyle(fontFamily: 'Nunito', fontSize: size, fontWeight: weight, color: color);

/// The name is all a waiter needs: the register lets the phone in.
class BarLinkForm extends ConsumerStatefulWidget {
  const BarLinkForm({
    super.key,
    required this.code,
    this.confirmLabel = 'Conectar',
    this.busyLabel = 'Conectando…',
    required this.onDone,
    this.onCancel,
  });

  /// The one that came in the invitation, or the one this phone already uses.
  final String? code;
  final String confirmLabel;
  final String busyLabel;
  final VoidCallback onDone;

  /// Closes the dialog when omitted.
  final VoidCallback? onCancel;

  @override
  ConsumerState<BarLinkForm> createState() => _BarLinkFormState();
}

class _BarLinkFormState extends ConsumerState<BarLinkForm> {
  late final _name = TextEditingController(text: ref.read(barLinkProvider.notifier).savedName);
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_busy) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Escribe tu nombre: es lo que verá la barra.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref.read(barLinkProvider.notifier).link(widget.code, name);
    if (!mounted) return;
    if (result == WaiterCheck.ok) {
      widget.onDone();
      return;
    }
    setState(() {
      _busy = false;
      _error = switch (result) {
        WaiterCheck.notReady =>
          'La barra todavía no tiene contraseña. Primero hay que crearla en la pantalla de la caja.',
        WaiterCheck.nameTaken => 'Ya hay otro $name en la barra. Agrega tu apellido o una inicial.',
        _ => 'No se pudo conectar. Revisa el internet e intenta de nuevo.',
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Tu nombre', style: _text(12.5, FontWeight.w700, scheme.onSurface)),
        const SizedBox(height: 4),
        PwaTextField(
          controller: _name,
          hint: 'Ej. Camilo',
          fontSize: 15,
          textCapitalization: TextCapitalization.words,
          inputFormatters: [LengthLimitingTextInputFormatter(kMaxWaiterName)],
          onSubmitted: (_) => _connect(),
        ),
        const SizedBox(height: 4),
        Text(
          'Así sale en cada pedido que mandas. No se puede repetir con el de otro mesero.',
          style: _text(12, FontWeight.w400, scheme.onSurfaceVariant),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: _text(13, FontWeight.w700, AppColors.statusRed)),
        ],
        const SizedBox(height: 16),
        PwaDialogActions(
          confirmLabel: _busy ? widget.busyLabel : widget.confirmLabel,
          busy: _busy,
          onConfirm: _connect,
          onCancel: widget.onCancel,
        ),
      ],
    );
  }
}

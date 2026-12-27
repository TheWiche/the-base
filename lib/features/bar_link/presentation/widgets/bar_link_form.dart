import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/pwa_dialog_actions.dart';
import '../../../../core/widgets/pwa_text_field.dart';
import '../../data/bar_socket.dart';
import '../../domain/bar_link.dart';
import '../providers/bar_link_provider.dart';

TextStyle _text(double size, FontWeight weight, Color? color) =>
    TextStyle(fontFamily: 'Nunito', fontSize: size, fontWeight: weight, color: color);

/// Name and code of the bar. With [fixedCode] it only asks for the name.
class BarLinkForm extends ConsumerStatefulWidget {
  const BarLinkForm({
    super.key,
    this.fixedCode,
    this.confirmLabel = 'Conectar',
    this.busyLabel = 'Conectando…',
    required this.onDone,
    this.onCancel,
  });

  final String? fixedCode;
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
  final _code = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (!mounted) return;
    final code = readBarInvite(text);
    setState(() {
      _error = code == null ? 'Lo que copiaste no es un código de la barra.' : null;
      if (code != null) _code.text = formatBarCode(code);
    });
  }

  Future<void> _connect() async {
    if (_busy) return;
    final name = _name.text.trim();
    final code = widget.fixedCode ?? readBarInvite(_code.text);
    if (name.isEmpty) {
      setState(() => _error = 'Escribe tu nombre: es lo que verá la barra.');
      return;
    }
    if (code == null) {
      setState(() => _error = 'El código tiene 8 letras y números.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref.read(barLinkProvider.notifier).link(code, name);
    if (!mounted) return;
    if (result == WaiterCheck.ok) {
      widget.onDone();
      return;
    }
    setState(() {
      _busy = false;
      _error = switch (result) {
        WaiterCheck.unknown => 'Ese código no existe. Revísalo en la pantalla de la barra.',
        WaiterCheck.nameTaken => 'Ya hay otro $name en la barra. Agrega tu apellido o una inicial.',
        _ => 'No se pudo conectar. Revisa el internet e intenta de nuevo.',
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = _text(12.5, FontWeight.w700, scheme.onSurface);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Tu nombre', style: label),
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
        if (widget.fixedCode == null) ...[
          const SizedBox(height: 12),
          Text('Código que muestra la pantalla', style: label),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: PwaTextField(
                  controller: _code,
                  hint: 'XXXX-XXXX',
                  fontSize: 15,
                  keyboardType: TextInputType.visiblePassword,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: const [_InviteFormatter()],
                  onSubmitted: (_) => _connect(),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _paste,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  foregroundColor: scheme.onSurface,
                  side: BorderSide(color: scheme.outline),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: const Icon(LucideIcons.clipboardPaste, size: 15),
                label: Text('Pegar', style: _text(13, FontWeight.w800, null)),
              ),
            ],
          ),
        ],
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

/// The code typed by hand, or the whole invitation pasted.
class _InviteFormatter extends TextInputFormatter {
  const _InviteFormatter();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final invited = newValue.text.length > 12 ? readBarInvite(newValue.text) : null;
    final typed = newValue.text.toUpperCase();
    final text = invited != null
        ? formatBarCode(invited)
        : typed.length > 12
            ? typed.substring(0, 12)
            : typed;
    if (text.length == newValue.text.length) return newValue.copyWith(text: text);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

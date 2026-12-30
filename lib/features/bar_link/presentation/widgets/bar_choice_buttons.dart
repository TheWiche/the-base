import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/theme/app_colors.dart';

/// Two explicit buttons instead of a switch: a switch left in the wrong position would send
/// forgotten orders to the bar again, or hide new ones from it.
class BarChoiceButtons extends StatelessWidget {
  const BarChoiceButtons({
    super.key,
    required this.sendLabel,
    required this.onChoose,
    this.enabled = true,
    this.soldOut = const [],
  });

  final String sendLabel;
  final bool enabled;

  /// Products of this order the bar no longer has: it can only be noted down.
  final List<String> soldOut;
  final void Function(bool toBar) onChoose;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    final canSend = enabled && soldOut.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (soldOut.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Se acabó: ${soldOut.join(', ')}. Quítalo para enviar el pedido a la barra.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Nunito',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.statusRed,
              ),
            ),
          ),
        Opacity(
          opacity: canSend ? 1 : 0.5,
          child: FilledButton.icon(
            onPressed: canSend ? () => onChoose(true) : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: AppColors.primary,
              disabledBackgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              disabledForegroundColor: Colors.white,
              elevation: 0,
              shape: shape,
            ),
            icon: const Icon(LucideIcons.send, size: 17),
            label: Text(
              sendLabel,
              style: const TextStyle(
                fontFamily: 'Nunito',
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: enabled ? () => onChoose(false) : null,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(46),
            foregroundColor: scheme.onSurface,
            side: BorderSide(color: scheme.outline),
            shape: shape,
          ),
          icon: const Icon(LucideIcons.notebookPen, size: 16),
          label: const Text(
            'Solo anotar, sin pedirlo a la barra',
            style: TextStyle(fontFamily: 'Nunito', fontSize: 14, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../theme/app_colors.dart';

enum AppToastType { success, error, info }

/// Aviso flotante como el de la PWA: una sola tarjeta centrada 80 px sobre el
/// borde inferior, que sube 6 px al entrar, dura 3,2 s (4,8 s con acción) y se
/// puede cerrar con la X. Un aviso nuevo reemplaza al anterior.
abstract final class AppToast {
  static OverlayEntry? _current;

  static void show(
    BuildContext context,
    String message, {
    AppToastType type = AppToastType.success,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    showOn(
      Overlay.maybeOf(context, rootOverlay: true),
      message,
      type: type,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }

  /// Muestra el aviso en un [OverlayState] ya capturado.
  ///
  /// Úsalo cuando la pantalla puede cerrarse antes de que el aviso salga
  /// (tras guardar un pago, por ejemplo): capturas
  /// `Overlay.of(context, rootOverlay: true)` antes del `await` y el aviso
  /// aparece igual. El contexto del `Navigator` raíz NO sirve: está por encima
  /// del overlay y no lo encuentra.
  static void showOn(
    OverlayState? overlay,
    String message, {
    AppToastType type = AppToastType.success,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    if (overlay == null || !overlay.mounted) return;
    final previous = _current;
    if (previous != null && previous.mounted) previous.remove();
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _ToastWidget(
        message: message,
        type: type,
        actionLabel: actionLabel,
        onAction: onAction,
        onDismiss: () {
          if (entry.mounted) entry.remove();
          if (identical(_current, entry)) _current = null;
        },
      ),
    );
    _current = entry;
    overlay.insert(entry);
  }

  static void success(
    BuildContext context,
    String m, {
    String? actionLabel,
    VoidCallback? onAction,
  }) =>
      show(context, m, type: AppToastType.success, actionLabel: actionLabel, onAction: onAction);
  static void error(BuildContext context, String m) => show(context, m, type: AppToastType.error);
  static void info(BuildContext context, String m) => show(context, m, type: AppToastType.info);

  static void successOn(OverlayState? overlay, String m) =>
      showOn(overlay, m, type: AppToastType.success);
  static void errorOn(OverlayState? overlay, String m) =>
      showOn(overlay, m, type: AppToastType.error);
  static void infoOn(OverlayState? overlay, String m) =>
      showOn(overlay, m, type: AppToastType.info);
}

class _ToastWidget extends StatefulWidget {
  const _ToastWidget({
    required this.message,
    required this.type,
    required this.onDismiss,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final AppToastType type;
  final VoidCallback onDismiss;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  State<_ToastWidget> createState() => _ToastWidgetState();
}

class _ToastWidgetState extends State<_ToastWidget> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 140),
  );
  late final Animation<double> _anim = CurvedAnimation(
    parent: _ctrl,
    curve: const Cubic(0.2, 0, 0, 1),
  );
  Timer? _timer;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _ctrl.forward();
    // Con acción "Deshacer" se deja más tiempo para que el usuario alcance a tocar.
    final visible = widget.onAction != null
        ? const Duration(milliseconds: 4800)
        : const Duration(milliseconds: 3200);
    _timer = Timer(visible, _close);
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    widget.onDismiss();
  }

  void _handleAction() {
    final action = widget.onAction;
    _close();
    action?.call();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  ({Color bg, Color fg, IconData icon}) _style(ColorScheme scheme) => switch (widget.type) {
        AppToastType.success => (
            bg: AppColors.secondaryDark,
            fg: Colors.white,
            icon: LucideIcons.circleCheck,
          ),
        AppToastType.error => (
            bg: const Color(0xFFDC2626),
            fg: Colors.white,
            icon: LucideIcons.circleAlert,
          ),
        AppToastType.info => (bg: scheme.onSurface, fg: scheme.surface, icon: LucideIcons.info),
      };

  @override
  Widget build(BuildContext context) {
    final s = _style(Theme.of(context).colorScheme);
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;
    final hasAction = widget.actionLabel != null && widget.onAction != null;
    const textStyle = TextStyle(fontFamily: 'Nunito', fontSize: 14, fontWeight: FontWeight.w700);

    return Positioned(
      left: 0,
      right: 0,
      bottom: 80 + bottomInset,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 448 + 32),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: AnimatedBuilder(
              animation: _anim,
              builder: (_, child) => Opacity(
                opacity: 0.92 + 0.08 * _anim.value,
                child: Transform.translate(offset: Offset(0, 6 * (1 - _anim.value)), child: child),
              ),
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: s.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Icon(s.icon, color: s.fg, size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.message,
                          style: textStyle.copyWith(color: s.fg, height: 1.35),
                        ),
                      ),
                      if (hasAction) ...[
                        const SizedBox(width: 10),
                        GestureDetector(
                          onTap: _handleAction,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              widget.actionLabel!.toUpperCase(),
                              style: TextStyle(
                                fontFamily: 'Nunito',
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                                color: s.fg,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 6),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _close,
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(
                            LucideIcons.x,
                            color: s.fg.withValues(alpha: 0.75),
                            size: 16,
                            semanticLabel: 'Cerrar aviso',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

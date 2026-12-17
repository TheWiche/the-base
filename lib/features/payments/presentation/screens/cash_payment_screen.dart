import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/pwa_page_header.dart';
import '../../../orders/presentation/providers/order_providers.dart';
import '../../../tables/domain/entities/table_session_entity.dart';
import '../../domain/entities/payment_receipt_entity.dart';
import '../providers/payment_providers.dart';

/// Pago en efectivo — total, monto recibido y vuelto en vivo, igual a
/// `CashPaymentScreen` de la PWA.
///
/// Recibe [PaymentNavigationArgs] vía GoRouter `extra`. Al confirmar registra
/// el pago y vuelve al cobro (o a Mesas si la cuenta quedó saldada).
class CashPaymentScreen extends ConsumerStatefulWidget {
  const CashPaymentScreen({super.key, required this.args});

  final PaymentNavigationArgs args;

  @override
  ConsumerState<CashPaymentScreen> createState() => _CashPaymentScreenState();
}

/// Billetes colombianos de acceso rápido.
const _quickBills = [10000, 20000, 50000, 100000];

TextStyle _txt(double size, FontWeight w, Color color,
        {double? height, double? spacing}) =>
    TextStyle(
      fontFamily: 'Nunito',
      fontSize: size,
      fontWeight: w,
      color: color,
      height: height,
      letterSpacing: spacing,
    );

class _CashPaymentScreenState extends ConsumerState<CashPaymentScreen> {
  final _receivedController = TextEditingController();
  int _receivedAmount = 0;
  bool _isRecording = false;

  int get _subtotal => widget.args.billSubtotal;

  int get _changeGiven =>
      _receivedAmount > _subtotal ? _receivedAmount - _subtotal : 0;

  bool get _isValid => _receivedAmount >= _subtotal && _subtotal > 0;

  @override
  void dispose() {
    _receivedController.dispose();
    super.dispose();
  }

  void _setReceived(int amount) {
    final text = amount == 0 ? '' : _dots(amount);
    _receivedController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() => _receivedAmount = amount);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: Column(
        children: [
          PwaPageHeader(
            title: 'Pago en Efectivo',
            onBack: () => context.pop(),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Total a cobrar ─────────────────────────────────────
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: scheme.outline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('TOTAL A COBRAR',
                            style: _txt(11, FontWeight.w900,
                                scheme.onSurfaceVariant,
                                spacing: 1.5, height: 1.45)),
                        const SizedBox(height: 4),
                        Text(
                          _subtotal.toCop,
                          style: _mono(32, scheme.onSurface),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Monto recibido ─────────────────────────────────────
                  Text('MONTO RECIBIDO',
                      style: _txt(11, FontWeight.w900, scheme.onSurfaceVariant,
                          spacing: 1.5, height: 1.45)),
                  const SizedBox(height: 8),
                  Container(
                    height: 58,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.primary, width: 2),
                    ),
                    child: Row(
                      children: [
                        Text('\$',
                            style: _txt(24, FontWeight.w800,
                                scheme.onSurfaceVariant)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _receivedController,
                            autofocus: true,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              _ThousandsSeparatorFormatter(),
                            ],
                            cursorColor: AppColors.primary,
                            style: _mono(24, scheme.onSurface),
                            decoration: InputDecoration(
                              isCollapsed: true,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              filled: false,
                              hintText: '0',
                              hintStyle: _mono(
                                  24,
                                  scheme.onSurfaceVariant
                                      .withValues(alpha: 0.4)),
                            ),
                            onChanged: (raw) => setState(() {
                              _receivedAmount =
                                  int.tryParse(raw.replaceAll('.', '')) ?? 0;
                            }),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (var i = 0; i < _quickBills.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(
                          child: InkWell(
                            onTap: () => _setReceived(_quickBills[i]),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: scheme.outline),
                              ),
                              child: Text(
                                '\$${_quickBills[i] ~/ 1000}k',
                                style: _txt(12, FontWeight.w700,
                                    scheme.onSurface, height: 1.35),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 20),

                  // ── Vuelto ─────────────────────────────────────────────
                  _ChangeDisplay(
                    received: _receivedAmount,
                    subtotal: _subtotal,
                    changeGiven: _changeGiven,
                    neutralFill: scheme.surfaceContainerLow,
                    dark: dark,
                  ),
                  const SizedBox(height: 20),

                  // ── Confirmar ──────────────────────────────────────────
                  Opacity(
                    opacity: (_isValid && !_isRecording) ? 1 : 0.4,
                    child: Material(
                      color: AppColors.statusGreen,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        onTap: (_isValid && !_isRecording)
                            ? _confirmPayment
                            : null,
                        borderRadius: BorderRadius.circular(14),
                        child: SizedBox(
                          height: 54,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(LucideIcons.circleCheck,
                                  size: 19, color: Colors.white),
                              const SizedBox(width: 8),
                              Text(
                                _isRecording ? 'Registrando...' : 'CONFIRMAR PAGO',
                                style: _txt(15, FontWeight.w800, Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmPayment() async {
    if (!_isValid || _isRecording) return;
    setState(() => _isRecording = true);

    // Se capturan antes del await: la pantalla puede cerrarse al saldar.
    final router = GoRouter.of(context);
    final toastContext = Navigator.of(context, rootNavigator: true).context;
    final sessionId = widget.args.sessionId;
    final change = _changeGiven;

    final failure = await ref.read(paymentNotifierProvider.notifier).recordPayment(
          RecordPaymentParams(
            tableSessionId: sessionId,
            selectedItemIds: widget.args.selectedItemIds,
            selectedQuantities: widget.args.selectedQuantities,
            amountPaid: _receivedAmount,
            billSubtotal: _subtotal,
            paymentMethod: PaymentMethod.cash,
            isGeneralAdvance: widget.args.isGeneralAdvance,
          ),
        );

    if (failure != null) {
      if (mounted) setState(() => _isRecording = false);
      if (toastContext.mounted) AppToast.error(toastContext, failure.message);
      return;
    }

    if (toastContext.mounted) {
      AppToast.success(
        toastContext,
        change > 0
            ? 'Pago registrado. Vuelto: ${change.toCop}'
            : 'Pago registrado: ${_subtotal.toCop}',
      );
    }
    if (!mounted) return;
    final session = await ref.read(sessionByIdProvider(sessionId).future);
    if (!mounted) return;
    if (session?.status == TableStatus.closed) {
      router.go('/tables');
    } else {
      router.pop();
    }
  }
}

// ── Vuelto ─────────────────────────────────────────────────────────────────────

class _ChangeDisplay extends StatelessWidget {
  const _ChangeDisplay({
    required this.received,
    required this.subtotal,
    required this.changeGiven,
    required this.neutralFill,
    required this.dark,
  });

  final int received;
  final int subtotal;
  final int changeGiven;
  final Color neutralFill;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isInsufficient = received > 0 && received < subtotal;
    final isExact = received == subtotal && received > 0;

    final Color statusColor = isInsufficient
        ? AppColors.statusRed
        : isExact
            ? AppColors.statusGreen
            : changeGiven > 0
                ? AppColors.primary
                : scheme.onSurfaceVariant;
    final label = isInsufficient
        ? 'MONTO INSUFICIENTE'
        : isExact
            ? 'PAGO EXACTO'
            : 'VUELTO';
    final icon = isInsufficient
        ? LucideIcons.triangleAlert
        : isExact
            ? LucideIcons.circleCheck
            : LucideIcons.arrowLeftRight;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: received > 0 ? statusColor.withValues(alpha: 0.08) : neutralFill,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: received > 0
              ? statusColor.withValues(alpha: 0.5)
              : scheme.outline,
          width: 2,
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 28, color: statusColor),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: _txt(11, FontWeight.w900, statusColor,
                        spacing: 1.5, height: 1.45)),
                const SizedBox(height: 2),
                Text(
                  isInsufficient
                      ? (subtotal - received).toAbsCop
                      : changeGiven > 0
                          ? changeGiven.toCop
                          : '\$ 0',
                  style: _mono(26, statusColor),
                ),
                if (isInsufficient)
                  Text(
                    'Faltan ${(subtotal - received).toCop} para completar la cuenta.',
                    style: _txt(12, FontWeight.w600, AppColors.statusRed,
                        height: 1.35),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Cifras en la fuente monoespaciada del tiquete (`font-mono-ticket`).
TextStyle _mono(double size, Color color) => TextStyle(
      fontFamily: 'SpaceMono',
      fontSize: size,
      fontWeight: FontWeight.w700,
      color: color,
      height: 1.3,
    );

String _dots(int number) {
  final s = number.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
    buf.write(s[i]);
  }
  return buf.toString();
}

// ── Formateador de miles ───────────────────────────────────────────────────────

class _ThousandsSeparatorFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll('.', '');
    if (digits.isEmpty) return newValue.copyWith(text: '');
    final number = int.tryParse(digits);
    if (number == null) return oldValue;
    final formatted = _dots(number);
    return newValue.copyWith(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

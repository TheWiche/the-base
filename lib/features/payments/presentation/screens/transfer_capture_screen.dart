import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/pwa_page_header.dart';
import '../../../orders/presentation/providers/order_providers.dart';
import '../../../tables/domain/entities/table_session_entity.dart';
import '../../domain/entities/payment_receipt_entity.dart';
import '../providers/payment_providers.dart';
import '../utils/photo_rotation.dart';

/// Cobro por transferencia, igual a `TransferCaptureScreen` de la PWA:
///
///   1. Foto del comprobante (cámara o galería).
///   2. Vista previa (fondo negro) → "Confirmar / Guardar".
///
/// Éxito → toast y vuelve al cobro (o a Mesas si la cuenta quedó saldada).
class TransferCaptureScreen extends ConsumerStatefulWidget {
  const TransferCaptureScreen({super.key, required this.args});

  final PaymentNavigationArgs args;

  @override
  ConsumerState<TransferCaptureScreen> createState() =>
      _TransferCaptureScreenState();
}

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

class _TransferCaptureScreenState extends ConsumerState<TransferCaptureScreen> {
  XFile? _photo;
  int _rotationTurns = 0;
  bool _processing = false;
  bool _recording = false;
  final TransferMethod _method = TransferMethod.values.first; // Nequi

  int get _subtotal => widget.args.billSubtotal;

  // ── Foto ──────────────────────────────────────────────────────────────────

  Future<void> _pickPhoto(ImageSource source) async {
    if (_processing) return;
    setState(() => _processing = true);
    XFile? file;
    try {
      file = await ImagePicker().pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1200,
        maxHeight: 1600,
        preferredCameraDevice: CameraDevice.rear,
      );
    } on Exception {
      if (mounted) {
        AppToast.error(context, 'No se pudo procesar la imagen seleccionada.');
      }
    }
    if (!mounted) return;
    setState(() {
      _processing = false;
      if (file != null) {
        _photo = file;
        _rotationTurns = 0;
      }
    });
  }

  // ── Registrar ─────────────────────────────────────────────────────────────

  Future<void> _recordPayment() async {
    final photo = _photo;
    if (photo == null || _recording || _subtotal <= 0) return;
    setState(() => _recording = true);

    // Se capturan antes del await: la pantalla puede cerrarse al saldar.
    final router = GoRouter.of(context);
    final toastContext = Navigator.of(context, rootNavigator: true).context;
    final sessionId = widget.args.sessionId;

    final effectivePath = await applyPhotoRotation(photo.path, _rotationTurns);
    final failure = await ref.read(paymentNotifierProvider.notifier).recordPayment(
          RecordPaymentParams(
            tableSessionId: sessionId,
            selectedItemIds: widget.args.selectedItemIds,
            selectedQuantities: widget.args.selectedQuantities,
            amountPaid: _subtotal,
            billSubtotal: _subtotal,
            paymentMethod: PaymentMethod.transfer,
            transferMethod: _method,
            photoSourcePath: effectivePath,
            isGeneralAdvance: widget.args.isGeneralAdvance,
          ),
        );

    if (failure != null) {
      if (mounted) setState(() => _recording = false);
      if (toastContext.mounted) AppToast.error(toastContext, failure.message);
      return;
    }

    if (toastContext.mounted) {
      AppToast.success(
        toastContext,
        'Transferencia registrada: ${_subtotal.toCop}. '
        'Recuerda legalizarla en caja.',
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

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final hasPhoto = _photo != null;
    final theme = Theme.of(context);

    // Con foto la pantalla entera es negra y el texto blanco (como la PWA).
    final header = PwaPageHeader(
      title: 'Comprobante de Transferencia',
      onBack: () => context.pop(),
    );

    return Scaffold(
      backgroundColor: hasPhoto ? Colors.black : null,
      body: Column(
        children: [
          hasPhoto
              ? Theme(
                  data: theme.copyWith(
                    scaffoldBackgroundColor: Colors.black,
                    colorScheme: theme.colorScheme.copyWith(
                      onSurface: Colors.white,
                      onSurfaceVariant: Colors.white70,
                      outline: Colors.white24,
                    ),
                  ),
                  child: header,
                )
              : header,
          Expanded(
            child: hasPhoto
                ? _PreviewBody(
                    photo: _photo!,
                    subtotal: _subtotal,
                    rotationTurns: _rotationTurns,
                    recording: _recording,
                    onRotate: () =>
                        setState(() => _rotationTurns = (_rotationTurns + 1) % 4),
                    onRetake: () => setState(() => _photo = null),
                    onRegister: _recordPayment,
                  )
                : _InitialBody(
                    subtotal: _subtotal,
                    processing: _processing,
                    onTakePhoto: () => _pickPhoto(ImageSource.camera),
                    onPickFromGallery: () => _pickPhoto(ImageSource.gallery),
                    onBackToBilling: () => context.pop(),
                  ),
          ),
        ],
      ),
    );
  }
}

// ── Sin foto ──────────────────────────────────────────────────────────────────

class _InitialBody extends StatelessWidget {
  const _InitialBody({
    required this.subtotal,
    required this.processing,
    required this.onTakePhoto,
    required this.onPickFromGallery,
    required this.onBackToBilling,
  });

  final int subtotal;
  final bool processing;
  final VoidCallback onTakePhoto;
  final VoidCallback onPickFromGallery;
  final VoidCallback onBackToBilling;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                    Text('MONTO A TRANSFERIR',
                        style: _txt(11, FontWeight.w900, scheme.onSurfaceVariant,
                            spacing: 1.5, height: 1.45)),
                    const SizedBox(height: 4),
                    Text(
                      subtotal.toCop,
                      style: const TextStyle(
                        fontFamily: 'SpaceMono',
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                        color: AppColors.statusBlue,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(LucideIcons.info,
                        size: 20, color: AppColors.primary),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      subtotal <= 0
                          ? 'No se detectó el monto a cobrar. Vuelve a la pantalla de cobro para seleccionar la cuenta.'
                          : 'Toma una foto clara del comprobante. Se guarda en '
                              '"Bonanza_Transferencias" y podrás verla en Comprobantes.',
                      style: _txt(14, FontWeight.w400, scheme.onSurfaceVariant,
                          height: 1.5),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: subtotal <= 0
                ? _SolidButton(
                    color: AppColors.primary,
                    height: 54,
                    onTap: onBackToBilling,
                    child: Text('Volver a Cobrar',
                        style: _txt(15, FontWeight.w800, Colors.white)),
                  )
                : Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: _SolidButton(
                          color: AppColors.statusBlue,
                          height: 54,
                          onTap: processing ? null : onTakePhoto,
                          child: _IconLabel(
                            icon: LucideIcons.camera,
                            iconSize: 20,
                            label: processing ? 'Procesando...' : 'TOMAR FOTO',
                            style: _txt(15, FontWeight.w800, Colors.white),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Opacity(
                          opacity: processing ? 0.5 : 1,
                          child: InkWell(
                            onTap: processing ? null : onPickFromGallery,
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              height: 54,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                    color: scheme.outline, width: 1.5),
                              ),
                              child: _IconLabel(
                                icon: LucideIcons.image,
                                iconSize: 18,
                                label: 'GALERÍA',
                                style:
                                    _txt(14, FontWeight.w800, scheme.onSurface),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

// ── Con foto ──────────────────────────────────────────────────────────────────

class _PreviewBody extends StatelessWidget {
  const _PreviewBody({
    required this.photo,
    required this.subtotal,
    required this.rotationTurns,
    required this.recording,
    required this.onRotate,
    required this.onRetake,
    required this.onRegister,
  });

  final XFile photo;
  final int subtotal;
  final int rotationTurns;
  final bool recording;
  final VoidCallback onRotate;
  final VoidCallback onRetake;
  final VoidCallback onRegister;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 12 + bottomInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: Colors.black),
                  InteractiveViewer(
                    child: RotatedBox(
                      quarterTurns: rotationTurns,
                      child: Image.file(File(photo.path), fit: BoxFit.contain),
                    ),
                  ),
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Material(
                      color: Colors.black.withValues(alpha: 0.6),
                      shape: const CircleBorder(),
                      child: InkWell(
                        onTap: onRotate,
                        customBorder: const CircleBorder(),
                        child: const Padding(
                          padding: EdgeInsets.all(12),
                          child: Icon(LucideIcons.rotateCw,
                              size: 20, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Transferencia por ${subtotal.toCop}',
            textAlign: TextAlign.center,
            style: _txt(15, FontWeight.w700, Colors.white, height: 1.5),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Opacity(
                  opacity: recording ? 0.5 : 1,
                  child: InkWell(
                    onTap: recording ? null : onRetake,
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      height: 52,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.4),
                          width: 2,
                        ),
                      ),
                      child: _IconLabel(
                        icon: LucideIcons.undo2,
                        iconSize: 17,
                        gap: 6,
                        label: 'Repetir Foto',
                        style: _txt(13, FontWeight.w700, Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: _SolidButton(
                  color: AppColors.statusGreen,
                  height: 52,
                  onTap: recording ? null : onRegister,
                  child: _IconLabel(
                    icon: LucideIcons.check,
                    iconSize: 18,
                    gap: 6,
                    label: recording ? 'Registrando...' : 'Confirmar / Guardar',
                    style: _txt(14, FontWeight.w800, Colors.white),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Piezas compartidas ────────────────────────────────────────────────────────

class _IconLabel extends StatelessWidget {
  const _IconLabel({
    required this.icon,
    required this.iconSize,
    required this.label,
    required this.style,
    this.gap = 8,
  });

  final IconData icon;
  final double iconSize;
  final String label;
  final TextStyle style;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: iconSize, color: style.color),
        SizedBox(width: gap),
        Flexible(
          child: Text(label,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
        ),
      ],
    );
  }
}

class _SolidButton extends StatelessWidget {
  const _SolidButton({
    required this.color,
    required this.height,
    required this.onTap,
    required this.child,
  });

  final Color color;
  final double height;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: height,
            width: double.infinity,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

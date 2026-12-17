import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/errors/result.dart';
import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/gallery/gallery_saver.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/pwa_page_header.dart';
import '../../domain/entities/payment_receipt_entity.dart';
import '../providers/payment_providers.dart';
import '../utils/photo_rotation.dart';

const _orange = Color(0xFFE65100);
const _quickAmounts = [10000, 20000, 50000, 100000];

/// Comprobante suelto (`StandaloneTransferScreen` de la PWA): foto de una
/// transferencia sin mesa, solo informativa.
///
/// Se guarda como un [PaymentReceipt] con `tableSessionId = 0`: no toca el saldo
/// ni la deuda, solo cuenta en el total vendido para auditoría del turno.
class StandaloneTransferScreen extends ConsumerStatefulWidget {
  const StandaloneTransferScreen({super.key});

  @override
  ConsumerState<StandaloneTransferScreen> createState() =>
      _StandaloneTransferScreenState();
}

class _StandaloneTransferScreenState
    extends ConsumerState<StandaloneTransferScreen> {
  XFile? _photo;
  int _rotationTurns = 0;
  bool _saving = false;

  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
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
      if (!mounted) return;
      AppToast.error(context, 'No se pudo procesar la foto.');
      return;
    }
    if (!mounted || file == null) return;
    setState(() {
      _photo = file;
      _rotationTurns = 0;
    });
  }

  Future<void> _save() async {
    final photo = _photo;
    if (photo == null || _saving) return;

    final rawAmount =
        int.tryParse(_amountController.text.replaceAll(RegExp(r'\D'), '')) ?? 0;
    if (rawAmount <= 0) {
      AppToast.error(context, 'Ingresa el monto de la transferencia.');
      return;
    }

    setState(() => _saving = true);
    // La pantalla se cierra al guardar: el aviso sale en el overlay raíz.
    final toastOverlay = Overlay.of(context, rootOverlay: true);
    final router = GoRouter.of(context);

    try {
      final effectivePath = await applyPhotoRotation(photo.path, _rotationTurns);
      final note = _noteController.text.trim();
      final result =
          await ref.read(paymentRepositoryProvider).recordStandaloneTransfer(
                amount: rawAmount,
                photoSourcePath: effectivePath,
                transferMethod: TransferMethod.other,
                note: note.isNotEmpty ? note : 'Transferencia independiente',
              );

      if (result case Err(:final failure)) {
        AppToast.errorOn(toastOverlay, failure.message);
        if (mounted) setState(() => _saving = false);
        return;
      }

      // Copia en la galería del teléfono (conveniencia, nunca bloquea).
      await GallerySaver.saveImage(
        sourcePath: effectivePath,
        fileName: 'suelta_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );

      AppToast.successOn(
        toastOverlay,
        '📸 Comprobante suelto de ${rawAmount.toCop} guardado para auditoría. (No afecta saldo ni deuda).',
      );
      if (mounted) router.pop();
    } catch (e) {
      AppToast.errorOn(toastOverlay, 'No se pudo guardar la transferencia: $e');
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          PwaPageHeader(
            title: 'Comprobante Suelto (Informativo)',
            onBack: () => context.canPop() ? context.pop() : context.go('/'),
          ),
          Expanded(
            child: _photo == null
                ? _InitialBody(
                    onTakePhoto: () => _pickPhoto(ImageSource.camera),
                    onPickFromGallery: () => _pickPhoto(ImageSource.gallery),
                  )
                : _PreviewBody(
                    photo: _photo!,
                    rotationTurns: _rotationTurns,
                    amountController: _amountController,
                    noteController: _noteController,
                    saving: _saving,
                    onRotate: () =>
                        setState(() => _rotationTurns = (_rotationTurns + 1) % 4),
                    onRetake: () => setState(() {
                      _photo = null;
                      _rotationTurns = 0;
                    }),
                    onSave: _save,
                  ),
          ),
        ],
      ),
    );
  }
}

// ── Estado inicial ────────────────────────────────────────────────────────────

class _InitialBody extends StatelessWidget {
  const _InitialBody({
    required this.onTakePhoto,
    required this.onPickFromGallery,
  });

  final VoidCallback onTakePhoto;
  final VoidCallback onPickFromGallery;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _orange.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _orange.withValues(alpha: 0.4), width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(LucideIcons.receiptText, size: 20, color: _orange),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'REGISTRO INFORMATIVO / AUDITORÍA',
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.8,
                          color: _orange,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Captura un comprobante de transferencia sin mesa asociada como respaldo informativo y de registro.',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 14,
                    height: 1.55,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '⚠️ REGLA: Este comprobante NO se suma ni se resta del Saldo Disponible del mesero ni afecta la Deuda Base. Solo se registra en el Total Vendido para auditoría de turno.',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 13.5,
                    height: 1.55,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 52,
                    child: FilledButton.icon(
                      onPressed: onTakePhoto,
                      style: FilledButton.styleFrom(
                        backgroundColor: _orange,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(LucideIcons.camera, size: 19),
                      label: const Text(
                        'TOMAR FOTO',
                        style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 14,
                            fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: OutlinedButton.icon(
                      onPressed: onPickFromGallery,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: scheme.onSurface,
                        side: BorderSide(color: scheme.outline, width: 1.5),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      icon: const Icon(LucideIcons.image, size: 18),
                      label: const Text(
                        'GALERÍA',
                        style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 13,
                            fontWeight: FontWeight.w700),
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

// ── Vista previa + datos ──────────────────────────────────────────────────────

class _PreviewBody extends StatelessWidget {
  const _PreviewBody({
    required this.photo,
    required this.rotationTurns,
    required this.amountController,
    required this.noteController,
    required this.saving,
    required this.onRotate,
    required this.onRetake,
    required this.onSave,
  });

  final XFile photo;
  final int rotationTurns;
  final TextEditingController amountController;
  final TextEditingController noteController;
  final bool saving;
  final VoidCallback onRotate;
  final VoidCallback onRetake;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fieldBg = Theme.of(context).scaffoldBackgroundColor;
    final labelStyle = TextStyle(
      fontFamily: 'Nunito',
      fontSize: 11,
      fontWeight: FontWeight.w900,
      letterSpacing: 0.8,
      color: scheme.onSurfaceVariant,
    );

    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 220,
          child: ColoredBox(
            color: Colors.black,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Center(
                  child: RotatedBox(
                    quarterTurns: rotationTurns,
                    child: Image.file(File(photo.path), fit: BoxFit.contain),
                  ),
                ),
                Positioned(
                  top: 12,
                  left: 12,
                  child: Material(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      onTap: onRetake,
                      borderRadius: BorderRadius.circular(8),
                      child: const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.refreshCw,
                                size: 14, color: Colors.white),
                            SizedBox(width: 4),
                            Text(
                              'Cambiar',
                              style: TextStyle(
                                fontFamily: 'Nunito',
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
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
                        padding: EdgeInsets.all(10),
                        child: Icon(LucideIcons.rotateCw,
                            size: 18, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned.fill(
          top: 208,
          child: Container(
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              border: Border(top: BorderSide(color: scheme.outline)),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('VALOR DE LA TRANSFERENCIA', style: labelStyle),
                  const SizedBox(height: 6),
                  Container(
                    height: 52,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: fieldBg,
                      borderRadius: BorderRadius.circular(12),
                      border:
                          Border.all(color: _orange.withValues(alpha: 0.5)),
                    ),
                    child: Row(
                      children: [
                        const Text(
                          '\$',
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: _orange,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: TextField(
                            controller: amountController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            cursorColor: _orange,
                            style: const TextStyle(
                              fontFamily: 'Nunito',
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: _orange,
                            ),
                            decoration: InputDecoration(
                              hintText: '0',
                              hintStyle: TextStyle(
                                fontFamily: 'Nunito',
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: _orange.withValues(alpha: 0.35),
                              ),
                              border: InputBorder.none,
                              isCollapsed: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final q in _quickAmounts)
                        InkWell(
                          onTap: () => amountController.text = '$q',
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(
                              color: dark
                                  ? AppColors.darkCard
                                  : AppColors.lightCard,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: scheme.outline),
                            ),
                            child: Text(
                              q.toCop,
                              style: TextStyle(
                                fontFamily: 'Nunito',
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text('CONCEPTO (OPCIONAL)', style: labelStyle),
                  const SizedBox(height: 6),
                  Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: fieldBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: scheme.outline),
                    ),
                    child: TextField(
                      controller: noteController,
                      textCapitalization: TextCapitalization.sentences,
                      cursorColor: AppColors.primary,
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Ej. Pago barra, Propina suelta, Anticipo',
                        hintStyle: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
                        ),
                        border: InputBorder.none,
                        isCollapsed: true,
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 13),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Opacity(
                    opacity: saving ? 0.5 : 1,
                    child: SizedBox(
                      height: 52,
                      child: FilledButton.icon(
                        onPressed: saving ? null : onSave,
                        style: FilledButton.styleFrom(
                          backgroundColor: _orange,
                          disabledBackgroundColor: _orange,
                          foregroundColor: Colors.white,
                          disabledForegroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        icon: const Icon(LucideIcons.circleCheck, size: 18),
                        label: Text(
                          saving ? 'Guardando...' : 'GUARDAR REGISTRO INFORMATIVO',
                          style: const TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

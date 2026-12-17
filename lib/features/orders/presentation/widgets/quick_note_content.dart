import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/pwa_text_field.dart';
import '../../../products/domain/entities/product_entity.dart';
import 'sub_sheet_parts.dart';

class QuickNoteContent extends StatefulWidget {
  const QuickNoteContent({
    super.key,
    required this.product,
    required this.onAdd,
  });

  final ProductEntity product;
  final void Function(int qty, String? note) onAdd;

  @override
  State<QuickNoteContent> createState() => _QuickNoteContentState();
}

class _QuickNoteContentState extends State<QuickNoteContent> {
  final _noteCtrl = TextEditingController();
  final _selected = <String>[];
  int _qty = 1;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final parts = [..._selected];
    final custom = _noteCtrl.text.trim();
    if (custom.isNotEmpty && !parts.contains(custom)) parts.add(custom);
    widget.onAdd(_qty, parts.isEmpty ? null : parts.join(', '));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = widget.product;
    final noNotes = _selected.isEmpty && _noteCtrl.text.trim().isEmpty;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name, style: sheetT(18, FontWeight.w700, scheme.onSurface, height: 1.4)),
                    Text('${p.price.toCop} · Personalizar',
                        style: sheetT(13, FontWeight.w700, AppColors.primary, height: 1.4)),
                  ],
                ),
              ),
              const SheetCloseButton(padding: 4),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Cantidad', style: sheetT(15, FontWeight.w700, scheme.onSurface)),
              SheetQtyStepper(qty: _qty, onChanged: (v) => setState(() => _qty = v)),
            ],
          ),
          if (p.defaultNotes.isNotEmpty) ...[
            const SizedBox(height: 16),
            const SheetSectionLabel('MODIFICADORES RÁPIDOS'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final n in p.defaultNotes)
                  SheetNoteChip(
                    label: n,
                    selected: _selected.contains(n),
                    onTap: () => setState(() {
                      _selected.contains(n) ? _selected.remove(n) : _selected.add(n);
                    }),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          const SheetSectionLabel('NOTA PERSONALIZADA (OPCIONAL)'),
          const SizedBox(height: 6),
          PwaTextField(
            controller: _noteCtrl,
            hint: 'Ej: sin hielo, vaso escarchado...',
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 16),
          SheetPrimaryButton(
            icon: LucideIcons.check,
            label: noNotes ? 'Agregar sin notas ($_qty)' : 'Agregar con nota ($_qty)',
            onTap: _submit,
          ),
        ],
      ),
    );
  }
}

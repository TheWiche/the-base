import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/pwa_sheet.dart';
import '../providers/tip_providers.dart';
import 'tips_sheet.dart';

/// Total corrido de propinas del turno, con un toque para anotar más
/// (`TipsCard` de la PWA).
class TipsCard extends ConsumerWidget {
  const TipsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final count = ref.watch(tipsProvider).valueOrNull?.length ?? 0;
    final total = ref.watch(tipsTotalProvider);

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          HapticFeedback.lightImpact();
          showPwaSheet<void>(context: context, builder: (_) => const TipsSheet());
        },
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: scheme.outline),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.statusGreen.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(LucideIcons.handCoins, size: 21, color: AppColors.statusGreen),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PROPINAS DEL TURNO',
                      style: tipsText(11, FontWeight.w900, scheme.onSurfaceVariant, spacing: 1.2),
                    ),
                    Text.rich(
                      TextSpan(
                        text: total.toCop,
                        children: [
                          if (count > 0)
                            TextSpan(
                              text: '  $count ${count == 1 ? 'registro' : 'registros'}',
                              style: tipsText(12, FontWeight.w700, scheme.onSurfaceVariant),
                            ),
                        ],
                      ),
                      style: tipsText(20, FontWeight.w900, scheme.onSurface),
                    ),
                  ],
                ),
              ),
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: AppColors.statusGreen,
                  shape: BoxShape.circle,
                ),
                child: const Icon(LucideIcons.plus, size: 20, color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

TextStyle tipsText(double size, FontWeight weight, Color color, {double? spacing}) => TextStyle(
      fontFamily: 'Nunito',
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: 1.25,
      letterSpacing: spacing,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

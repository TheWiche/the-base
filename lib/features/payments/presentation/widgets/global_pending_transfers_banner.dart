import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../dashboard/presentation/providers/dashboard_providers.dart';

/// Banner global persistente de advertencia para transferencias sin cobrar en caja.
///
/// Aparece en la parte superior de todas las pantallas principales mientras
/// existan comprobantes pendientes de legalización. Alto contraste (naranja/ámbar).
/// Al tocarlo en cualquier pantalla, despliega un BottomSheet modal en 1 clic
/// con la lista de transferencias y el botón directo "COBRADO EN CAJA".
class GlobalPendingTransfersBanner extends ConsumerWidget {
  const GlobalPendingTransfersBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingList = ref.watch(pendingTransfersProvider);
    if (pendingList.isEmpty) return const SizedBox.shrink();

    final totalAmount = pendingList.fold<int>(0, (sum, r) => sum + r.amountPaid);
    final count = pendingList.length;

    // Barra de estado de alta visibilidad para exteriores (luz solar directa)
    return Material(
      color: const Color(0xFFE65100), // Ámbar quemado de alto impacto visual
      elevation: 4,
      child: SafeArea(
        bottom: false,
        child: InkWell(
          onTap: () {
            HapticFeedback.mediumImpact();
            context.push('/legalizacion');
          },
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimensions.pagePaddingH,
              vertical: 10,
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: Colors.white24,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    LucideIcons.zap,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '⚡ $count ${count == 1 ? "transferencia" : "transferencias"} sin mostrar en caja (${totalAmount.toCop})',
                    style: AppTextStyles.labelMedium.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusSm),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'IR',
                        style: AppTextStyles.statusBadge.copyWith(
                          color: const Color(0xFFE65100),
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        LucideIcons.chevronRight,
                        color: Color(0xFFE65100),
                        size: 16,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/errors/result.dart';
import '../../../../core/services/table_counter_service.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../dashboard/presentation/providers/dashboard_providers.dart';
import '../../../orders/presentation/providers/order_providers.dart';
import '../../../tables/domain/entities/table_session_entity.dart';
import '../../../tables/presentation/widgets/new_table_dialog.dart';
import '../../../tips/presentation/widgets/tips_card.dart';
import '../widgets/base_vs_deuda_card.dart';
import '../widgets/inicio_hero_header.dart';
import '../widgets/inicio_stats.dart';
import '../widgets/thumb_zone_actions.dart';

/// Pantalla de inicio — optimizada para uso con una sola mano (Thumb Zone).
///
/// Prioriza accesos de gran tamaño para:
///   • "Nueva Mesa" (abre diálogo y navega de inmediato a tomar pedido).
///   • "El Radar" (pedidos en preparación con badge en tiempo real).
///   • "Cámara Rápida" (captura de comprobantes de transferencia sueltos).
///   • Estado de "Base vs. Deuda" (control financiero visible de un vistazo).
class InicioScreen extends ConsumerStatefulWidget {
  const InicioScreen({super.key});

  @override
  ConsumerState<InicioScreen> createState() => _InicioScreenState();
}

class _InicioScreenState extends ConsumerState<InicioScreen> with SingleTickerProviderStateMixin {
  // Persists for the app session — entrance animation plays once on first visit.
  static bool _hasEntrancePlayed = false;

  late AnimationController _ctrl;

  late Animation<double> _headerAnim;
  late Animation<double> _baseDeudaAnim;
  late Animation<double> _statsAnim;
  late Animation<double> _actionsAnim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      duration: const Duration(milliseconds: 900),
      vsync: this,
    );

    _headerAnim = _interval(0.00, 0.40);
    _baseDeudaAnim = _interval(0.12, 0.52);
    _statsAnim = _interval(0.25, 0.65);
    _actionsAnim = _interval(0.38, 0.78);

    if (_hasEntrancePlayed) {
      _ctrl.value = 1.0;
    } else {
      _ctrl.forward();
      _hasEntrancePlayed = true;
    }
  }

  Animation<double> _interval(double begin, double end) => CurvedAnimation(
        parent: _ctrl,
        curve: Interval(begin, end, curve: Curves.easeOutCubic),
      );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Widget _fadeSlide({
    required Animation<double> anim,
    required Widget child,
    Offset begin = const Offset(0, 0.22),
  }) {
    return FadeTransition(
      opacity: anim,
      child: SlideTransition(
        position: Tween<Offset>(begin: begin, end: Offset.zero).animate(anim),
        child: child,
      ),
    );
  }

  Future<void> _openNewTable() async {
    final counter = TableCounterService();
    final previewNumber = await counter.peekNextTableNumber();
    if (!mounted) return;

    showDialog<void>(
      context: context,
      builder: (_) => NewTableDialog(
        tableNumber: previewNumber,
        onOpen: (apodo) async {
          final assignedNumber = await counter.nextTableNumber();
          final result = await ref
              .read(openTableUseCaseProvider)
              .call(tableNumber: assignedNumber, apodo: apodo);
          if (!mounted) return;
          if (result case Ok(:final value)) {
            // Navega de inmediato a la comanda de la mesa creada
            context.push('/tables/${value.id}/orders');
          } else if (result case Err(:final failure)) {
            AppToast.error(context, failure.message);
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final walletAsync = ref.watch(enrichedWalletSummaryProvider);
    final sessionsAsync = ref.watch(activeSessionsProvider);
    final radarCount = ref.watch(pendingRadarCountProvider);

    final summary = walletAsync.valueOrNull;
    final hasShift = summary?.hasInitialBase ?? false;
    final openTables =
        sessionsAsync.valueOrNull?.where((s) => s.status == TableStatus.open).length ?? 0;

    return Scaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // ── Header con toggle día/noche ─────────────────────────────
          SliverToBoxAdapter(
            child: _fadeSlide(
              anim: _headerAnim,
              begin: const Offset(0, -0.15),
              child: InicioHeroHeader(isDark: isDark, hasShift: hasShift),
            ),
          ),

          // ── Estado Financiero: Base vs. Deuda ────────────────────────
          SliverToBoxAdapter(
            child: _fadeSlide(
              anim: _baseDeudaAnim,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.pagePaddingH,
                  0,
                  AppDimensions.pagePaddingH,
                  AppDimensions.space16,
                ),
                child: InicioBaseVsDeudaCard(
                  summary: summary,
                  hasShift: hasShift,
                  isDark: isDark,
                  onTap: () => context.go('/'),
                ),
              ),
            ),
          ),

          // ── Mini Stats Rápidas ──────────────────────────────────────
          SliverToBoxAdapter(
            child: _fadeSlide(
              anim: _statsAnim,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.pagePaddingH,
                ),
                child: InicioStatsRow(
                  openTables: openTables,
                  radarCount: radarCount,
                  balance: summary?.availableBalance ?? 0,
                  isDark: isDark,
                ),
              ),
            ),
          ),

          if (hasShift)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  AppDimensions.pagePaddingH,
                  AppDimensions.space12,
                  AppDimensions.pagePaddingH,
                  0,
                ),
                child: TipsCard(),
              ),
            ),

          const SliverToBoxAdapter(
            child: SizedBox(height: AppDimensions.space20),
          ),

          // ── Acciones Ergonómicas (Thumb Zone) ────────────────────────
          SliverToBoxAdapter(
            child: _fadeSlide(
              anim: _actionsAnim,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.pagePaddingH,
                ),
                // Without a shift this screen is not reachable (see the shell),
                // so there is nothing to offer here.
                child: hasShift
                    ? InicioThumbZoneActions(
                        isDark: isDark,
                        onNewTable: _openNewTable,
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ),

          const SliverToBoxAdapter(
            child: SizedBox(height: AppDimensions.space64),
          ),
        ],
      ),
    );
  }
}

// ── Hero Header ────────────────────────────────────────────────────────────────

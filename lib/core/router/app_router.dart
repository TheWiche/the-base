import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../features/bar_link/domain/bar_link.dart';
import '../../features/bar_link/presentation/providers/bar_link_provider.dart';
import '../../features/bar_link/presentation/screens/bar_screen.dart';
import '../../features/bar_link/presentation/screens/join_bar_screen.dart';
import '../../features/base_management/presentation/providers/base_wallet_providers.dart';
import '../../features/base_management/presentation/screens/base_wallet_screen.dart';
import '../../features/cierre/presentation/screens/cierre_screen.dart';
import '../../features/dashboard/presentation/providers/dashboard_providers.dart';
import '../../features/dashboard/presentation/screens/legalization_screen.dart';
import '../../features/inicio/presentation/screens/inicio_screen.dart';
import '../../features/orders/presentation/providers/order_providers.dart';
import '../../features/orders/presentation/screens/table_order_screen.dart';
import '../../features/payments/presentation/providers/payment_providers.dart';
import '../../features/payments/presentation/screens/billing_screen.dart';
import '../../features/payments/presentation/screens/cash_payment_screen.dart';
import '../../features/payments/presentation/screens/comprobantes_screen.dart';
import '../../features/payments/presentation/screens/standalone_transfer_screen.dart';
import '../../features/payments/presentation/screens/transfer_capture_screen.dart';
import '../../features/payments/presentation/widgets/global_pending_transfers_banner.dart';
import '../../features/products/presentation/screens/category_manager_screen.dart';
import '../../features/products/presentation/screens/products_screen.dart';
import '../../features/radar/presentation/screens/radar_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import '../../features/shift_history/presentation/screens/reports_screen.dart';
import '../../features/shift_history/presentation/screens/shift_history_detail_screen.dart';
import '../../features/shift_history/presentation/screens/shift_history_screen.dart';
import '../../features/tables/presentation/screens/table_history_detail_screen.dart';
import '../../features/tables/presentation/screens/table_history_screen.dart';
import '../../features/tables/presentation/screens/tables_screen.dart';
import '../theme/app_colors.dart';
import '../theme/theme_provider.dart';

// ── Route name constants ───────────────────────────────────────────────────────

abstract final class AppRoutes {
  static const String inicio = '/inicio';
  static const String dashboard = '/'; // Billetera
  static const String radar = '/radar';
  static const String tables = '/tables';
  static const String tableDetail = '/tables/:tableId';
  static const String legalizacion = '/legalizacion';
  static const String tableOrders = '/tables/:sessionId/orders';
  static const String products = '/products';
  static const String billing = '/billing/:sessionId';
  static const String cashPayment = '/billing/:sessionId/cash';
  static const String transferCapture = '/billing/:sessionId/transfer';
  static const String cierre = '/cierre';
  static const String settings = '/settings';
  static const String barScreen = '/barra';
}

// ── Shell destinations — order defines tab position ───────────────────────────

class _ShellDest {
  const _ShellDest({
    required this.route,
    required this.label,
    required this.icon,
    this.activeIcon,
  });
  final String route;
  final String label;
  final IconData icon;
  final IconData? activeIcon;
}

const _shellDests = <_ShellDest>[
  _ShellDest(
    route: AppRoutes.inicio,
    label: 'Inicio',
    icon: LucideIcons.house,
    activeIcon: LucideIcons.house,
  ),
  _ShellDest(
    route: AppRoutes.tables,
    label: 'Mesas',
    icon: LucideIcons.utensilsCrossed,
    activeIcon: LucideIcons.utensilsCrossed,
  ),
  _ShellDest(
    route: AppRoutes.radar,
    label: 'Pedidos',
    icon: LucideIcons.receiptText,
    activeIcon: LucideIcons.receiptText,
  ),
  _ShellDest(
    route: AppRoutes.dashboard,
    label: 'Billetera',
    icon: LucideIcons.wallet,
    activeIcon: LucideIcons.wallet,
  ),
  _ShellDest(
    route: AppRoutes.cierre,
    label: 'Cierre',
    icon: LucideIcons.lock,
    activeIcon: LucideIcons.lock,
  ),
];

// ── Custom page transition ─────────────────────────────────────────────────────

Page<T> _slidePage<T>(LocalKey key, Widget child) => CustomTransitionPage<T>(
      key: key,
      child: child,
      transitionDuration: const Duration(milliseconds: 340),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      transitionsBuilder: (context, animation, secondary, child) {
        final slide = Tween<Offset>(
          begin: const Offset(0, 1),
          end: Offset.zero,
        ).animate(CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        ));
        final fade = Tween<double>(begin: 0, end: 1).animate(
          CurvedAnimation(
            parent: animation,
            curve: const Interval(0, 0.5, curve: Curves.easeIn),
          ),
        );
        return FadeTransition(
          opacity: fade,
          child: SlideTransition(position: slide, child: child),
        );
      },
    );

// ── GoRouter instance ──────────────────────────────────────────────────────────

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.inicio,
    debugLogDiagnostics: false,
    routes: [
      // ── Shell with animated bottom nav ──────────────────────────────────
      ShellRoute(
        builder: (context, state, child) => _AppShell(child: child),
        routes: [
          GoRoute(
            path: AppRoutes.inicio,
            pageBuilder: (_, __) => const NoTransitionPage(child: InicioScreen()),
          ),
          GoRoute(
            path: AppRoutes.tables,
            pageBuilder: (_, __) => const NoTransitionPage(child: TablesScreen()),
          ),
          GoRoute(
            path: AppRoutes.radar,
            pageBuilder: (_, __) => const NoTransitionPage(child: RadarScreen()),
          ),
          GoRoute(
            path: AppRoutes.dashboard,
            pageBuilder: (_, __) => const NoTransitionPage(child: BaseWalletScreen()),
          ),
          GoRoute(
            path: AppRoutes.cierre,
            pageBuilder: (_, __) => const NoTransitionPage(child: CierreScreen()),
          ),
        ],
      ),

      // ── Full-screen routes (slide from bottom, no bottom nav) ──────────
      GoRoute(
        path: '/tables/historial',
        pageBuilder: (context, state) => _slidePage(state.pageKey, const TableHistoryScreen()),
      ),

      GoRoute(
        path: '/tables/historial/:sessionId',
        pageBuilder: (context, state) {
          final raw = state.pathParameters['sessionId'] ?? '0';
          final sessionId = int.tryParse(raw) ?? 0;
          return _slidePage(
            state.pageKey,
            TableHistoryDetailScreen(sessionId: sessionId),
          );
        },
      ),

      GoRoute(
        path: '/tables/:sessionId/orders',
        pageBuilder: (context, state) {
          final raw = state.pathParameters['sessionId'] ?? '0';
          final sessionId = int.tryParse(raw) ?? 0;
          return _slidePage(
            state.pageKey,
            TableOrderScreen(sessionId: sessionId),
          );
        },
      ),

      GoRoute(
        path: '/billing/:sessionId',
        pageBuilder: (context, state) {
          final raw = state.pathParameters['sessionId'] ?? '0';
          final sessionId = int.tryParse(raw) ?? 0;
          return _slidePage(state.pageKey, BillingScreen(sessionId: sessionId));
        },
        routes: [
          GoRoute(
            path: 'cash',
            pageBuilder: (context, state) => _slidePage(
              state.pageKey,
              CashPaymentScreen(args: state.extra as PaymentNavigationArgs),
            ),
          ),
          GoRoute(
            path: 'transfer',
            pageBuilder: (context, state) => _slidePage(
              state.pageKey,
              TransferCaptureScreen(args: state.extra as PaymentNavigationArgs),
            ),
          ),
        ],
      ),

      GoRoute(
        path: '/transferencias/captura-suelta',
        pageBuilder: (context, state) =>
            _slidePage(state.pageKey, const StandaloneTransferScreen()),
      ),

      GoRoute(
        path: '/comprobantes',
        pageBuilder: (context, state) => _slidePage(state.pageKey, const ComprobantesScreen()),
      ),

      GoRoute(
        path: '/cierre/historial',
        pageBuilder: (context, state) => _slidePage(state.pageKey, const ShiftHistoryScreen()),
        routes: [
          GoRoute(
            path: ':id',
            pageBuilder: (context, state) {
              final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
              return _slidePage(state.pageKey, ShiftHistoryDetailScreen(shiftId: id));
            },
          ),
        ],
      ),

      GoRoute(
        path: AppRoutes.legalizacion,
        pageBuilder: (context, state) => _slidePage(state.pageKey, const LegalizationScreen()),
      ),

      GoRoute(
        path: AppRoutes.products,
        pageBuilder: (context, state) => _slidePage(state.pageKey, const ProductsScreen()),
        routes: [
          GoRoute(
            path: 'categories',
            pageBuilder: (context, state) =>
                _slidePage(state.pageKey, const CategoryManagerScreen()),
          ),
        ],
      ),

      GoRoute(
        path: AppRoutes.settings,
        pageBuilder: (context, state) => _slidePage(state.pageKey, const SettingsScreen()),
      ),

      GoRoute(
        path: AppRoutes.barScreen,
        pageBuilder: (context, state) => _slidePage(state.pageKey, const BarScreen()),
      ),

      // Invitation link, opened from outside the app.
      GoRoute(
        path: kInvitePath,
        pageBuilder: (context, state) => _slidePage(
          state.pageKey,
          JoinBarScreen(code: readBarInvite(state.uri.toString())),
        ),
      ),

      GoRoute(
        path: '/reportes',
        pageBuilder: (context, state) => _slidePage(state.pageKey, const ReportsScreen()),
      ),
    ],
  );
});

// ── Shell scaffold ─────────────────────────────────────────────────────────────

class _AppShell extends ConsumerWidget {
  const _AppShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = GoRouterState.of(context).uri.toString();
    final currentIdx = _indexFromLocation(location);
    final radarCount = ref.watch(pendingRadarCountProvider);
    final barDot = ref.watch(
      barLinkProvider.select(
        (s) => s.outItemIds.isNotEmpty
            ? AppColors.statusRed
            : s.readyItemIds.isNotEmpty
                ? AppColors.statusGreen
                : null,
      ),
    );

    // Derive isDark directly from Riverpod — bypasses any Theme.of(context)
    // inconsistency in the bottomNavigationBar slot on MIUI/Xiaomi devices.
    final themeMode = ref.watch(themeModeProvider);
    final isDark = themeMode == ThemeMode.dark ||
        (themeMode == ThemeMode.system &&
            MediaQuery.of(context).platformBrightness == Brightness.dark);
    final pendingTransfers = ref.watch(pendingTransfersProvider);
    final hasPending = pendingTransfers.isNotEmpty;

    // Unknown while loading: only hide things once we know there is no shift.
    final wallet = ref.watch(baseWalletProvider).valueOrNull;
    final noShift = wallet != null && !wallet.hasInitialBase;
    // Without a shift the only screen is the wallet ('/'), where it can start.
    final redirectHome = noShift && location != '/';
    if (redirectHome) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.go('/');
      });
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
        systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarColor: hasPending ? const Color(0xFFE65100) : Colors.transparent,
        statusBarIconBrightness:
            hasPending ? Brightness.light : (isDark ? Brightness.light : Brightness.dark),
      ),
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Column(
          children: [
            const GlobalPendingTransfersBanner(),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: hasPending,
                child: redirectHome ? const SizedBox.shrink() : child,
              ),
            ),
            if (!noShift)
              _NavBar(
                currentIndex: currentIdx,
                radarCount: radarCount,
                barDot: barDot,
                isDark: isDark,
                onTap: (i) {
                  HapticFeedback.selectionClick();
                  context.go(_shellDests[i].route);
                },
              ),
          ],
        ),
      ),
    );
  }

  static int _indexFromLocation(String location) {
    for (var i = _shellDests.length - 1; i >= 0; i--) {
      final route = _shellDests[i].route;
      if (route == '/') {
        if (location == '/') return i;
      } else if (location.startsWith(route)) {
        return i;
      }
    }
    return 0;
  }
}

// ── Bottom navigation bar ─────────────────────────────────────────────────────

class _NavBar extends StatelessWidget {
  const _NavBar({
    required this.currentIndex,
    required this.radarCount,
    required this.barDot,
    required this.isDark,
    required this.onTap,
  });

  final int currentIndex;
  final int radarCount;

  /// The bar has orders ready (green) or ran out of something (red).
  final Color? barDot;
  final bool isDark;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;
    final bg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final inactiveColor = isDark ? AppColors.darkOnSurfaceVariant : AppColors.lightOnSurfaceVariant;
    final dividerColor = isDark ? AppColors.darkOutline : AppColors.lightOutline;

    return Container(
      decoration: BoxDecoration(color: bg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Divider(height: 1, thickness: 1, color: dividerColor),
          SizedBox(
            height: 64,
            child: Row(
              children: List.generate(_shellDests.length, (i) {
                final dest = _shellDests[i];
                final selected = i == currentIndex;
                final endColor = selected ? AppColors.primary : inactiveColor;

                return Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onTap(i),
                    // TweenAnimationBuilder anima el color de gris↔violeta
                    // sin ningún AnimationController ni StatefulWidget.
                    child: TweenAnimationBuilder<Color?>(
                      tween: ColorTween(end: endColor),
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      builder: (context, animColor, _) {
                        final c = animColor ?? endColor;

                        // Igual a la PWA: icono 23, escala 1.05 al estar activo.
                        Widget icon = AnimatedScale(
                          scale: selected ? 1.05 : 1.0,
                          duration: const Duration(milliseconds: 100),
                          child: Icon(dest.icon, size: 23, color: c),
                        );

                        if (i == 2 && radarCount > 0) {
                          icon = Stack(
                            clipBehavior: Clip.none,
                            children: [
                              icon,
                              Positioned(
                                top: -6,
                                right: -10,
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minWidth: 18,
                                    minHeight: 18,
                                  ),
                                  padding: const EdgeInsets.symmetric(horizontal: 4),
                                  alignment: Alignment.center,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFD97706),
                                    borderRadius: BorderRadius.all(Radius.circular(9)),
                                  ),
                                  child: Text(
                                    '$radarCount',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                      height: 1.0,
                                    ),
                                  ),
                                ),
                              ),
                              if (barDot != null)
                                Positioned(
                                  top: -4,
                                  left: -8,
                                  child: Semantics(
                                    label: barDot == AppColors.statusRed
                                        ? 'En la barra se acabó algo'
                                        : 'Hay pedidos listos en la barra',
                                    child: Container(
                                      width: 12,
                                      height: 12,
                                      decoration: BoxDecoration(
                                        color: barDot,
                                        shape: BoxShape.circle,
                                        border: Border.all(color: bg, width: 2),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        }

                        return Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            icon,
                            const SizedBox(height: 4),
                            Text(
                              dest.label,
                              style: TextStyle(
                                fontFamily: 'Nunito',
                                color: c,
                                fontSize: 10.5,
                                height: 1.0,
                                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                );
              }),
            ),
          ),
          SizedBox(height: bottomInset),
        ],
      ),
    );
  }
}

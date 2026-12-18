import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../../../../core/extensions/int_extensions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/pwa_formatters.dart';
import '../../../../core/widgets/pwa_page_header.dart';
import '../../../../core/widgets/pwa_search_field.dart';
import '../../../orders/presentation/providers/order_providers.dart';
import '../../domain/entities/table_session_entity.dart';
import '../providers/table_history_providers.dart';

/// Historial de Mesas (`TableHistoryScreen` de la PWA): mesas cerradas, la más
/// reciente primero, con búsqueda por mesa, apodo o código de factura.
class TableHistoryScreen extends ConsumerStatefulWidget {
  const TableHistoryScreen({super.key});

  @override
  ConsumerState<TableHistoryScreen> createState() => _TableHistoryScreenState();
}

class _TableHistoryScreenState extends ConsumerState<TableHistoryScreen> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<TableSessionEntity> _filter(List<TableSessionEntity> sessions) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return sessions;
    return sessions.where((s) {
      final mesa = 'mesa ${s.tableNumber}';
      final apodo = (s.apodo ?? '').toLowerCase();
      final code = (s.verificationCode ?? '').toLowerCase();
      return mesa.contains(q) || apodo.contains(q) || code.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final sessionsAsync = ref.watch(closedSessionsProvider);
    final sessions = sessionsAsync.valueOrNull ?? const <TableSessionEntity>[];
    final filtered = _filter(sessions);
    final count = sessions.length;

    return Scaffold(
      body: Column(
        children: [
          PwaPageHeader(
            title: 'Historial de Mesas',
            subtitle: '$count ${count == 1 ? 'mesa cerrada' : 'mesas cerradas'}',
            onBack: () => context.canPop() ? context.pop() : context.go('/tables'),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                if (sessions.isNotEmpty) ...[
                  PwaSearchField(
                    controller: _controller,
                    hint: 'Buscar mesa, apodo o código de factura...',
                    onChanged: (v) => setState(() => _query = v),
                    onClear: () {
                      _controller.clear();
                      setState(() => _query = '');
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                if (sessionsAsync.isLoading)
                  const _Message('Cargando mesas cerradas...')
                else if (filtered.isEmpty)
                  _EmptyCard(noSessions: sessions.isEmpty)
                else
                  for (var i = 0; i < filtered.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    HistorySessionCard(
                      session: filtered[i],
                      onTap: () => context.push('/tables/historial/${filtered[i].id}'),
                    ),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Opacity(
        opacity: 0.6,
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.noSessions});

  final bool noSessions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outline),
      ),
      child: Column(
        children: [
          Opacity(
            opacity: 0.4,
            child: Icon(LucideIcons.history, size: 38, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          Text(
            noSessions ? 'No hay mesas cerradas aún' : 'Sin coincidencias para tu búsqueda',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            noSessions
                ? 'Cuando liquides y cierres una mesa aparecerá aquí con su factura verificada.'
                : 'Prueba buscando por número de mesa, apodo o código.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 13,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta de una mesa cerrada en el historial.
class HistorySessionCard extends ConsumerWidget {
  const HistorySessionCard({super.key, required this.session, required this.onTap});

  final TableSessionEntity session;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final info = ref.watch(tableHistorySummaryProvider(session.id)).valueOrNull;
    final apodo = session.apodo?.trim();
    final hasApodo = apodo != null && apodo.isNotEmpty;
    final code = session.verificationCode;
    final soft = scheme.onSurfaceVariant;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: scheme.outline),
            boxShadow: [
              BoxShadow(
                color: dark ? const Color(0x61000000) : const Color(0x0F2D2A26),
                blurRadius: dark ? 10 : 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (hasApodo) ...[
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 180),
                            child: Text(
                              apodo,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'Nunito',
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'MESA ${session.tableNumber}',
                              style: TextStyle(
                                fontFamily: 'Nunito',
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: soft,
                              ),
                            ),
                          ),
                        ] else
                          Text(
                            'MESA ${session.tableNumber}',
                            style: TextStyle(
                              fontFamily: 'SpaceMono',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                          ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.statusGreen.withValues(alpha: dark ? 0.16 : 0.2),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(LucideIcons.circleCheck, size: 11, color: AppColors.statusGreen),
                              SizedBox(width: 4),
                              Text(
                                'CERRADA',
                                style: TextStyle(
                                  fontFamily: 'Nunito',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.statusGreen,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.clock, size: 12, color: soft),
                            const SizedBox(width: 4),
                            Text(
                              formatDateShort(session.openedAt) +
                                  (session.closedAt != null
                                      ? ' → ${formatTimeHHmm(session.closedAt!)}'
                                      : ''),
                              style: TextStyle(
                                fontFamily: 'Nunito',
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: soft,
                              ),
                            ),
                          ],
                        ),
                        if (info != null)
                          Text(
                            '· ${info.itemCount} ${info.itemCount == 1 ? 'ítem' : 'ítems'}',
                            style: TextStyle(
                              fontFamily: 'Nunito',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: soft,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    (info?.total ?? 0).toCop,
                    style: TextStyle(
                      fontFamily: 'SpaceMono',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                  if (code != null && code.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.shieldCheck, size: 11, color: soft),
                        const SizedBox(width: 4),
                        Text(
                          '#$code',
                          style: TextStyle(
                            fontFamily: 'SpaceMono',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: soft,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

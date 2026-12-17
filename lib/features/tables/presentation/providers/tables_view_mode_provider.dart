// Vista de mesas (tarjetas / lista / compacta), persistida en SharedPreferences.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/theme/theme_provider.dart';

const String _kTablesViewModeKey = 'thebase_tables_view_mode';

const String _kTablesLegacyListKey = 'thebase_tables_list_mode';

enum TablesViewMode {
  cards('Tarjetas', LucideIcons.layoutGrid),
  list('Lista', LucideIcons.list),
  compact('Compacta', LucideIcons.rows3);

  const TablesViewMode(this.label, this.icon);
  final String label;
  final IconData icon;

  TablesViewMode get next => TablesViewMode.values[(index + 1) % TablesViewMode.values.length];
}

final tablesViewModeProvider = StateNotifierProvider<TablesViewModeNotifier, TablesViewMode>((ref) {
  return TablesViewModeNotifier(ref.watch(sharedPreferencesProvider));
});

class TablesViewModeNotifier extends StateNotifier<TablesViewMode> {
  TablesViewModeNotifier(this._prefs) : super(_initial(_prefs));
  final SharedPreferences _prefs;

  static TablesViewMode _initial(SharedPreferences prefs) {
    final saved = prefs.getString(_kTablesViewModeKey);
    for (final m in TablesViewMode.values) {
      if (m.name == saved) return m;
    }
    // Instalaciones antiguas solo guardaban un booleano de lista.
    return (prefs.getBool(_kTablesLegacyListKey) ?? false)
        ? TablesViewMode.list
        : TablesViewMode.cards;
  }

  void cycle() {
    state = state.next;
    _prefs.setString(_kTablesViewModeKey, state.name);
    _prefs.setBool(_kTablesLegacyListKey, state == TablesViewMode.list);
  }
}

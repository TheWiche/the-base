import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/theme_provider.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

/// Íconos elegibles para categorías del menú — lista curada, solo temática de
/// bar/restaurante (nada de emojis). key estable → ícono Material.
const Map<String, IconData> kCategoryIconChoices = {
  'coctel': LucideIcons.martini,
  'cerveza': LucideIcons.beer,
  'vino': LucideIcons.wine,
  'botella': LucideIcons.wine,
  'gaseosa': LucideIcons.cupSoda,
  'agua': LucideIcons.droplets,
  'cafe': LucideIcons.coffee,
  'te': LucideIcons.coffee,
  'frio': LucideIcons.snowflake,
  'paleta': LucideIcons.iceCreamCone,
  'batido': LucideIcons.blend,
  'fiesta': LucideIcons.partyPopper,
  'noche': LucideIcons.partyPopper,
  'comida': LucideIcons.utensils,
  'rapida': LucideIcons.sandwich,
  'hamburguesa': LucideIcons.sandwich,
  'pizza': LucideIcons.pizza,
  'postre': LucideIcons.cake,
  'picada': LucideIcons.utensils,
  'mariscos': LucideIcons.fish,
  'desayuno': LucideIcons.croissant,
  'destacado': LucideIcons.star,
  'promo': LucideIcons.tag,
  'otros': LucideIcons.layoutGrid,
};

/// Default inteligente cuando la categoría no tiene ícono asignado.
String defaultIconKeyFor(String category) {
  final c = category.toLowerCase();
  if (c.contains('mojito') || c.contains('coctel')) return 'coctel';
  if (c.contains('michelada')) return 'cerveza';
  if (c.contains('fría') || c.contains('fria') || c.contains('cerve')) {
    return 'cerveza';
  }
  if (c.contains('granizado')) return 'frio';
  if (c.contains('gaseosa') || c.contains('soda')) return 'gaseosa';
  if (c.contains('paleta') || c.contains('helado')) return 'paleta';
  if (c.contains('sangría') || c.contains('sangria') || c.contains('vino')) {
    return 'vino';
  }
  if (c.contains('licor') || c.contains('botella') || c.contains('descorche')) {
    return 'botella';
  }
  if (c.contains('agua')) return 'agua';
  if (c.contains('café') || c.contains('cafe')) return 'cafe';
  return 'otros';
}

const String _kCategoryIconsKey = 'thebase_category_icons';

/// Mapa categoría → key de ícono, persistido en SharedPreferences.
class CategoryIconsNotifier extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() {
    final prefs = ref.read(sharedPreferencesProvider);
    final raw = prefs.getString(_kCategoryIconsKey);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return const {};
    }
  }

  void setIcon(String category, String iconKey) {
    state = {...state, category: iconKey};
    _persist();
  }

  /// Mantiene el ícono al renombrar la categoría.
  void rename(String oldName, String newName) {
    if (!state.containsKey(oldName)) return;
    final next = {...state};
    next[newName] = next.remove(oldName)!;
    state = next;
    _persist();
  }

  void remove(String category) {
    if (!state.containsKey(category)) return;
    state = {...state}..remove(category);
    _persist();
  }

  void _persist() {
    ref
        .read(sharedPreferencesProvider)
        .setString(_kCategoryIconsKey, jsonEncode(state));
  }
}

final categoryIconsProvider =
    NotifierProvider<CategoryIconsNotifier, Map<String, String>>(
  CategoryIconsNotifier.new,
);

/// Ícono efectivo de una categoría (asignado o default inteligente).
IconData categoryIconFor(Map<String, String> assigned, String category) {
  final key = assigned[category] ?? defaultIconKeyFor(category);
  return kCategoryIconChoices[key] ?? LucideIcons.layoutGrid;
}

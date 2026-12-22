import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;

import '../theme/theme_provider.dart';

/// Un ícono elegible: nombre que se ve al mantener pulsado y su dibujo.
class CategoryIconOption {
  const CategoryIconOption(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Sección del selector de íconos.
class CategoryIconGroup {
  const CategoryIconGroup(this.title, this.icons);

  final String title;
  final Map<String, CategoryIconOption> icons;
}

/// Íconos elegibles para categorías del menú, por sección (solo temática de
/// bar/restaurante, nada de emojis). Las claves se guardan en los ajustes y son
/// las mismas de la PWA: nunca renombrar ni reutilizar una. Cada ícono aparece
/// una sola vez: dos claves nunca dibujan lo mismo.
const List<CategoryIconGroup> kCategoryIconGroups = [
  CategoryIconGroup('Licores', {
    'coctel': CategoryIconOption('Cóctel', LucideIcons.martini),
    'cerveza': CategoryIconOption('Cerveza', LucideIcons.beer),
    'sin_alcohol': CategoryIconOption('Sin alcohol', LucideIcons.beerOff),
    'vino': CategoryIconOption('Vino', LucideIcons.wine),
    'uva': CategoryIconOption('Uva', LucideIcons.grape),
    'lupulo': CategoryIconOption('Lúpulo', LucideIcons.hop),
    'botella': CategoryIconOption('Botella', LucideIcons.glassWater),
    'cereza': CategoryIconOption('Cereza', LucideIcons.cherry),
  }),
  CategoryIconGroup('Bebidas', {
    'gaseosa': CategoryIconOption('Gaseosa', LucideIcons.cupSoda),
    'agua': CategoryIconOption('Agua', LucideIcons.droplets),
    'cafe': CategoryIconOption('Café', LucideIcons.coffee),
    'batido': CategoryIconOption('Batido', LucideIcons.blend),
    'leche': CategoryIconOption('Leche', LucideIcons.milk),
    'citrico': CategoryIconOption('Cítrico', LucideIcons.citrus),
    'frio': CategoryIconOption('Granizado', LucideIcons.snowflake),
    'termo_frio': CategoryIconOption('Muy frío', LucideIcons.thermometerSnowflake),
    'paleta': CategoryIconOption('Paleta', LucideIcons.iceCream2),
    'cono': CategoryIconOption('Cono', LucideIcons.iceCreamCone),
    'helado': CategoryIconOption('Helado de agua', LucideIcons.popsicle),
    'fruta': CategoryIconOption('Fruta', LucideIcons.apple),
    'banano': CategoryIconOption('Banano', LucideIcons.banana),
    'hoja': CategoryIconOption('Hierbabuena', LucideIcons.leaf),
    'brote': CategoryIconOption('Brote', LucideIcons.sprout),
    'tropical': CategoryIconOption('Tropical', LucideIcons.treePalm),
  }),
  CategoryIconGroup('Comida', {
    'comida': CategoryIconOption('Comida', LucideIcons.utensils),
    'plato': CategoryIconOption('Plato', LucideIcons.utensilsCrossed),
    'chef': CategoryIconOption('Cocina', LucideIcons.chefHat),
    'olla': CategoryIconOption('Olla', LucideIcons.cookingPot),
    'sopa': CategoryIconOption('Sopa', LucideIcons.soup),
    'sandwich': CategoryIconOption('Sándwich', LucideIcons.sandwich),
    'pizza': CategoryIconOption('Pizza', LucideIcons.pizza),
    'carne': CategoryIconOption('Carne', LucideIcons.beef),
    'pollo': CategoryIconOption('Pollo', LucideIcons.drumstick),
    'jamon': CategoryIconOption('Jamón', LucideIcons.ham),
    'pescado': CategoryIconOption('Pescado', LucideIcons.fish),
    'concha': CategoryIconOption('Mariscos', LucideIcons.shell),
    'ensalada': CategoryIconOption('Ensalada', LucideIcons.salad),
    'zanahoria': CategoryIconOption('Verdura', LucideIcons.carrot),
    'trigo': CategoryIconOption('Trigo', LucideIcons.wheat),
    'pan': CategoryIconOption('Pan', LucideIcons.croissant),
    'huevo': CategoryIconOption('Huevo', LucideIcons.eggFried),
    'galleta': CategoryIconOption('Galleta', LucideIcons.cookie),
    'postre': CategoryIconOption('Postre', LucideIcons.cake),
    'porcion': CategoryIconOption('Porción', LucideIcons.cakeSlice),
    'dulce': CategoryIconOption('Dulce', LucideIcons.candy),
    'crispetas': CategoryIconOption('Crispetas', LucideIcons.popcorn),
    'nuez': CategoryIconOption('Nueces', LucideIcons.nut),
    'picada': CategoryIconOption('Picada', LucideIcons.flame),
    'frijol': CategoryIconOption('Fríjol', LucideIcons.bean),
    'vegano': CategoryIconOption('Vegano', LucideIcons.vegan),
  }),
  CategoryIconGroup('Otros', {
    'fiesta': CategoryIconOption('Fiesta', LucideIcons.partyPopper),
    'noche': CategoryIconOption('Noche', LucideIcons.moon),
    'sol': CategoryIconOption('Día', LucideIcons.sun),
    'musica': CategoryIconOption('Música', LucideIcons.music),
    'micro': CategoryIconOption('Karaoke', LucideIcons.mic),
    'dados': CategoryIconOption('Juegos', LucideIcons.dices),
    'cigarro': CategoryIconOption('Cigarrillo', LucideIcons.cigarette),
    'destacado': CategoryIconOption('Top', LucideIcons.star),
    'promo': CategoryIconOption('Promo', LucideIcons.tag),
    'porcentaje': CategoryIconOption('Descuento', LucideIcons.percent),
    'corona': CategoryIconOption('Premium', LucideIcons.crown),
    'gema': CategoryIconOption('Especial', LucideIcons.gem),
    'brillo': CategoryIconOption('Nuevo', LucideIcons.sparkles),
    'rayo': CategoryIconOption('Rápido', LucideIcons.zap),
    'regalo': CategoryIconOption('Regalo', LucideIcons.gift),
    'corazon': CategoryIconOption('Favorito', LucideIcons.heart),
    'trofeo': CategoryIconOption('Trofeo', LucideIcons.trophy),
    'flor': CategoryIconOption('Flor', LucideIcons.flower2),
    'reloj': CategoryIconOption('Reloj', LucideIcons.clock),
    'paquete': CategoryIconOption('Paquete', LucideIcons.package),
    'bolsa': CategoryIconOption('Para llevar', LucideIcons.shoppingBag),
    'domicilio': CategoryIconOption('Domicilio', LucideIcons.bike),
    'otros': CategoryIconOption('Otros', LucideIcons.layoutGrid),
  }),
];

/// Todas las claves elegibles, de las cuatro secciones juntas.
final Map<String, IconData> kCategoryIconChoices = {
  for (final group in kCategoryIconGroups)
    for (final entry in group.icons.entries) entry.key: entry.value.icon,
};

/// Claves que guardaron versiones anteriores y ahora comparten dibujo con otra.
const Map<String, String> kLegacyIconAliases = {
  'te': 'cafe',
  'rapida': 'sandwich',
  'hamburguesa': 'sandwich',
  'mariscos': 'plato',
  'desayuno': 'pan',
};

/// La clave vigente de [key] (resuelve las claves viejas).
String resolveIconKey(String key) => kLegacyIconAliases[key] ?? key;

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
    ref.read(sharedPreferencesProvider).setString(_kCategoryIconsKey, jsonEncode(state));
  }
}

final categoryIconsProvider = NotifierProvider<CategoryIconsNotifier, Map<String, String>>(
  CategoryIconsNotifier.new,
);

/// Ícono efectivo de una categoría (asignado o default inteligente).
IconData categoryIconFor(Map<String, String> assigned, String category) {
  final key = resolveIconKey(assigned[category] ?? defaultIconKeyFor(category));
  return kCategoryIconChoices[key] ?? LucideIcons.layoutGrid;
}

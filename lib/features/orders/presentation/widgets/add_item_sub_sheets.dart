// Sub-hojas del flujo "Agregar a la Mesa", iguales a las de la PWA
// (components/add-item/*). Se muestran dentro de `showPwaSheet`.
// ── Modelo y helpers ──────────────────────────────────────────────────────────

import '../../domain/entities/order_item_entity.dart';

export 'cart_review_content.dart';
export 'composable_base_content.dart';
export 'custom_item_content.dart';
export 'quick_note_content.dart';

/// Línea del carrito del sheet de agregar.
class CartEntry {
  CartEntry({
    required this.name,
    required this.price,
    required this.category,
    this.quantity = 1,
    this.note,
    this.menuCategory,
    this.subcategory,
  });

  final String name;
  final int price;
  final ProductCategory category;
  int quantity;
  String? note;
  final String? menuCategory;
  final String? subcategory;
}

/// "Cerveza Águila" → "Águila"; "Soda Hatsu Sola" → "Hatsu".
String baseLabel(String name) => name
    .replaceFirst(RegExp(r'^(Cerveza|Soda|Gaseosa)\s+'), '')
    .replaceFirst(RegExp(r'\s+Sola$'), '')
    .trim();

String baseGroupTitle(String category) {
  final c = category.toLowerCase();
  if (c.contains('fría') || c.contains('cerve')) return 'CERVEZA';
  if (c.contains('gaseosa') || c.contains('soda')) return 'SODA';
  return category.toUpperCase();
}

// ── Producto fuera del menú ───────────────────────────────────────────────────

// ── "Tu pedido" ───────────────────────────────────────────────────────────────

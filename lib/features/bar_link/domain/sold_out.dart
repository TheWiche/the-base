/// Names of composed products ("M. Cerveza · Poker") and what running out of one means.
library;

const _separator = ' · ';

/// "Cerveza Águila" → "Águila"; "Soda Hatsu Sola" → "Hatsu".
String baseLabel(String name) => name
    .replaceFirst(RegExp(r'^(Cerveza|Soda|Gaseosa)\s+'), '')
    .replaceFirst(RegExp(r'\s+Sola$'), '')
    .trim();

/// "Michelada de Cerveza" → "M. Cerveza" (así cabe en el tiquete).
String composedPrefix(String productName) =>
    productName.replaceFirst(RegExp(r'^Michelada\s+(de\s+)?', caseSensitive: false), 'M. ').trim();

String composedName(String product, String base) =>
    '${composedPrefix(product)}$_separator${baseLabel(base)}';

bool _same(String a, String b) => a.trim().toLowerCase() == b.trim().toLowerCase();

/// Without Poker there is no "M. Cerveza · Poker" either.
bool isSoldOut(String name, List<String> soldOut) {
  if (soldOut.isEmpty) return false;
  final parts = name.split(_separator);
  return soldOut.any(
    (s) =>
        _same(s, name) ||
        (parts.length > 1 && (_same(baseLabel(s), parts[1]) || _same(composedPrefix(s), parts[0]))),
  );
}

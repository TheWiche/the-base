/// Time formatters that match the PWA output exactly.
library;

/// `07:23 p. m.` (12-hour, zero padded, Spanish a. m./p. m.).
String formatTime12h(DateTime d) {
  final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final ampm = d.hour >= 12 ? 'p. m.' : 'a. m.';
  return '${h12.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} $ampm';
}

/// `19:23:05`.
String formatTimeHHmmss(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}:${d.second.toString().padLeft(2, '0')}';

/// `19:23` (24 h, sin segundos).
String formatTimeHHmm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

const _weekdays = [
  'Domingo',
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
];
const _monthsShort = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];
const _monthsLong = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// `Lunes 4 de mayo 2026 · 19:23` (`formatDateLong` de la PWA).
String formatDateLong(DateTime d) =>
    '${_weekdays[d.weekday % 7]} ${d.day} de ${_monthsLong[d.month - 1]} ${d.year} · ${formatTimeHHmm(d)}';

/// `04 may 2026 · 19:23` (`formatDateShort` de la PWA).
String formatDateShort(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_monthsShort[d.month - 1]} ${d.year} · ${formatTimeHHmm(d)}';

/// `4/5` (`formatDayMonth` de la PWA).
String formatDayMonth(DateTime d) => '${d.day}/${d.month}';

/// `4 may · 19:05` (`formatDateCompact` de la PWA).
String formatDateCompact(DateTime d) =>
    '${d.day} ${_monthsShort[d.month - 1]} · ${formatTimeHHmm(d)}';

/// `1234567` -> `1.234.567` (puntos de miles; ignora todo lo que no sea dígito).
String formatThousandsDots(String raw) {
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  return digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
}

/// Solo los dígitos de [raw] como entero (`'1.500'` -> 1500; vacío -> 0).
int parseDigits(String raw) => int.tryParse(raw.replaceAll(RegExp(r'\D'), '')) ?? 0;

/// Orden alfabético en español (sin distinguir mayúsculas ni tildes), como
/// `localeCompare(..., 'es')` de la PWA.
int compareEs(String a, String b) => foldAccents(a).compareTo(foldAccents(b));

String foldAccents(String s) {
  const from = 'áàäâéèëêíìïîóòöôúùüûñ';
  const to = 'aaaaeeeeiiiioooouuuun';
  final buffer = StringBuffer();
  for (final rune in s.toLowerCase().runes) {
    final ch = String.fromCharCode(rune);
    final i = from.indexOf(ch);
    buffer.write(i >= 0 ? to[i] : ch);
  }
  return buffer.toString();
}

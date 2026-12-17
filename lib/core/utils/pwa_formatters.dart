/// Time formatters that match the PWA output exactly.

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


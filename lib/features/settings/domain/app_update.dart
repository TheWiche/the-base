/// Última versión publicada de la app (release de GitHub).
class AppRelease {
  const AppRelease({
    required this.version,
    required this.name,
    required this.notes,
    required this.downloadUrl,
  });

  /// Sin la `v` inicial, ej. `1.16.0`.
  final String version;
  final String name;
  final String notes;

  /// APK del release; si no hay, la página del release.
  final String downloadUrl;
}

/// Resultado de buscar actualizaciones.
sealed class AppUpdateOutcome {
  const AppUpdateOutcome();
}

final class AppUpdateAvailable extends AppUpdateOutcome {
  const AppUpdateAvailable(this.release);

  final AppRelease release;
}

final class AppUpToDate extends AppUpdateOutcome {
  const AppUpToDate(this.version);

  final String version;
}

final class AppUpdateOffline extends AppUpdateOutcome {
  const AppUpdateOffline();
}

final class AppUpdateError extends AppUpdateOutcome {
  const AppUpdateError(this.message);

  final String message;
}

/// Convierte `v1.16.0`, `1.16.0+32` o `1.16` en `[1, 16, 0]`; null si no es versión.
List<int>? parseVersion(String raw) {
  final clean = raw.trim().replaceFirst(RegExp(r'^[vV]'), '').split(RegExp(r'[+-]')).first;
  final parts = clean.split('.');
  if (parts.isEmpty || parts.length > 4) return null;
  final numbers = <int>[];
  for (final p in parts) {
    final n = int.tryParse(p);
    if (n == null || n < 0) return null;
    numbers.add(n);
  }
  return numbers;
}

/// Positivo si [a] es más nueva que [b]; 0 si iguales; negativo si más vieja.
int compareVersions(String a, String b) {
  final pa = parseVersion(a);
  final pb = parseVersion(b);
  if (pa == null || pb == null) return 0;
  final length = pa.length > pb.length ? pa.length : pb.length;
  for (var i = 0; i < length; i++) {
    final x = i < pa.length ? pa[i] : 0;
    final y = i < pb.length ? pb[i] : 0;
    if (x != y) return x.compareTo(y);
  }
  return 0;
}

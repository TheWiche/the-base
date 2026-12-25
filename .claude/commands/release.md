# The Base — Release Checklist

Cada vez que vayas a hacer un release de The Base, sigue estos pasos en orden.

## Paso 1 — Bump de versión en pubspec.yaml

El formato es `version: MAJOR.MINOR.PATCH+BUILD`:
- `+BUILD` es el `versionCode` de Android (entero que sólo sube).
- `MAJOR.MINOR.PATCH` es el `versionName` visible.

Ejemplo: `1.18.0+5035` → `1.19.0+5036`

**`+BUILD` nunca puede bajar de 5035.** Hasta la v1.17.0 los APK por procesador salían con
1034, 2034 y 4034, y Android no instala encima un número menor. Desde la v1.18.0 los cuatro APK
de una versión llevan el mismo número (ver `android/app/build.gradle.kts`).

Edita `pubspec.yaml`:
```yaml
version: X.Y.Z+N   # incrementa ambos
```

## Paso 2 — Commit del bump

```bash
git add pubspec.yaml
git commit -m "chore: bump version to X.Y.Z"
```

## Paso 3 — Compilar los cuatro APK de release

Se firma con `android/key.properties`. Tiene que ser **la misma llave de siempre**: con otra,
los celulares no pueden actualizar sin desinstalar y perderían sus datos.

```bash
flutter build apk --release
flutter build apk --release --split-per-abi
```

Cópialos con el nombre que buscan la app y la página de descarga:
```bash
copy build\app\outputs\flutter-apk\app-release.apk the-base.apk
copy build\app\outputs\flutter-apk\app-arm64-v8a-release.apk TheBase_vX.Y.Z_arm64.apk
copy build\app\outputs\flutter-apk\app-armeabi-v7a-release.apk TheBase_vX.Y.Z_armeabi-v7a.apk
copy build\app\outputs\flutter-apk\app-x86_64-release.apk TheBase_vX.Y.Z_x86_64.apk
```

La app elige el suyo por el nombre (`arm64`, `armeabi`, `x86_64`); el que no tiene ninguna de
esas marcas (`the-base.apk`) es el universal y sirve para todos.

## Paso 4 — Tag de git y push

```bash
git tag vX.Y.Z
git push origin master --tags
```

## Paso 5 — Crear GitHub Release

```bash
gh release create vX.Y.Z the-base.apk TheBase_vX.Y.Z_arm64.apk \
  TheBase_vX.Y.Z_armeabi-v7a.apk TheBase_vX.Y.Z_x86_64.apk \
  --title "The Base vX.Y.Z" \
  --notes "Descripción de los cambios en esta versión."
```

Si `gh` no está disponible, hazlo manualmente en:
https://github.com/TheWiche/the-base/releases/new

- **Tag:** `vX.Y.Z`
- **Title:** `The Base vX.Y.Z`
- **Attach:** los cuatro APK del paso 3

## Paso 6 — Verificar el QR y el badge de versión

El landing page (`landing/index.html`) descarga siempre el APK desde
`releases/latest/download/the-base.apk`, así que no necesita cambios.

El badge de versión (`versionBadge`) se actualiza solo desde la API de GitHub.

---

> GitHub repo: https://github.com/TheWiche/the-base  
> Package Android: `com.thebase.app`  
> APK universal: `the-base.apk`

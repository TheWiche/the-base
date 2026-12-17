# Comprobacion previa a un commit (equivale a `npm run lint` + `format:check` + `test` de la PWA).
#   .\scripts\check.ps1          revisa formato, analisis y tests
#   .\scripts\check.ps1 -Fix     aplica formato y arreglos automaticos antes de revisar
param([switch]$Fix)

$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

# Los .g.dart los regenera build_runner: no se formatean (como .prettierignore).
$sources = @(Get-ChildItem lib, test -Recurse -Filter *.dart |
  Where-Object { $_.Name -notlike '*.g.dart' } |
  ForEach-Object { Resolve-Path -Relative $_.FullName })

# dart.bat limita la linea de comandos: se formatea por lotes.
function Invoke-DartFormat([string[]]$Flags) {
  $failed = $false
  for ($i = 0; $i -lt $sources.Count; $i += 25) {
    $last = [Math]::Min($i + 24, $sources.Count - 1)
    dart format @Flags $sources[$i..$last] | Out-Null
    if ($LASTEXITCODE -ne 0) { $failed = $true }
  }
  return -not $failed
}

if ($Fix) {
  dart fix --apply
  Invoke-DartFormat @() | Out-Null
}

if (-not (Invoke-DartFormat @('--output=none', '--set-exit-if-changed'))) {
  Write-Error 'Formato incorrecto: ejecuta .\scripts\check.ps1 -Fix'
  exit 1
}

flutter analyze --no-fatal-infos
if ($LASTEXITCODE -ne 0) { exit 1 }

flutter test
exit $LASTEXITCODE

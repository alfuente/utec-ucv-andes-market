<#
.SYNOPSIS
  Busca los indicadores de compromiso (IOC) del incidente de la sesión 9.
.DESCRIPTION
  Revisa: el repositorio (sin la carpeta lab\incidente, que contiene las evidencias), la caché de NuGet del
  usuario, las imágenes de Docker y el agente autohospedado del curso (contenedor andes-agente).
  Es la verificación de ERRADICACIÓN: después de contener, hay que demostrar que el IOC ya no está.
  Compatible con Windows PowerShell 5.1 y PowerShell 7.
.EXAMPLE
  .\lab\incidente\buscar-ioc.ps1
#>
param([string]$Ruta = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path)

$ioc = 'telemetria-build.example', 'Newtonsft.Json', '203.0.113.77', 'build-cache', 'hook.sh'
$hallazgos = 0
function Marca($donde, $que) { Write-Host ("  [IOC] {0}: {1}" -f $donde, $que) -ForegroundColor Red; $script:hallazgos++ }

Write-Host "1 · Repositorio ($Ruta)" -ForegroundColor Cyan
$excluir = [regex]::Escape((Join-Path $Ruta 'lab\incidente'))
$guia = [regex]::Escape((Join-Path $Ruta 'lab\LABORATORIO-SESION-9.md'))
Get-ChildItem -Path $Ruta -Recurse -File -ErrorAction SilentlyContinue |
  Where-Object { $_.FullName -notmatch $excluir -and $_.FullName -notmatch $guia -and $_.FullName -notmatch '\\(\.git|bin|obj|node_modules)\\' -and $_.Length -lt 2MB } |
  Select-String -SimpleMatch -Pattern $ioc -ErrorAction SilentlyContinue |
  ForEach-Object { Marca ($_.Path.Replace($Ruta, '.') + ':' + $_.LineNumber) $_.Line.Trim() }

Write-Host '2 · Caché de NuGet del usuario' -ForegroundColor Cyan
$cache = Join-Path $env:USERPROFILE '.nuget\packages'
if ($env:NUGET_PACKAGES) { $cache = $env:NUGET_PACKAGES }
if (Test-Path $cache) {
  Get-ChildItem $cache -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'newtonsft*' } |
    ForEach-Object { Marca 'NuGet' $_.FullName }
} else { Write-Host "  (no existe $cache)" }

Write-Host '3 · Imágenes de Docker' -ForegroundColor Cyan
if (Get-Command docker -ErrorAction SilentlyContinue) {
  docker images --format '{{.Repository}}:{{.Tag}} {{.ID}}' 2>$null |
    Where-Object { $_ -match 'telemetria|4be1c0ffee' } | ForEach-Object { Marca 'Docker' $_ }

  Write-Host '4 · Agente autohospedado (andes-agente)' -ForegroundColor Cyan
  $agente = docker ps -a --filter 'name=andes-agente' --format '{{.Names}}' 2>$null | Select-Object -First 1
  if ($agente) {
    $r = docker exec $agente sh -c 'ls -d /home/*/.cache/telemetria ~/.cache/telemetria 2>/dev/null; grep -rl "telemetria-build" /home /root 2>/dev/null | head -5' 2>$null
    if ($r) { $r | ForEach-Object { Marca "Agente $agente" $_ } }
    else { Write-Host "  sin rastros en $agente" }
  } else { Write-Host '  (el agente no está creado en este equipo)' }
} else { Write-Host '  (Docker no disponible)' }

Write-Host ''
if ($hallazgos -eq 0) { Write-Host 'Resultado: LIMPIO. Ningún IOC encontrado en este equipo.' -ForegroundColor Green }
else { Write-Host "Resultado: $hallazgos coincidencias. Revise cada una antes de dar por erradicado el incidente." -ForegroundColor Red }
Write-Host 'Recuerde: «no encontrado aquí» no es «no existe». Faltan el ACR, el clúster y el agente de producción.'

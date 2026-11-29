<#
.SYNOPSIS
  Preparación del laboratorio de la sesión 8 (observabilidad para seguridad) · curso DevSecOps UCV 2026
  (c) Alejandro Fuentes de la Hoz
.DESCRIPTION
  Ejecútelo ANTES de la clase, desde la raíz de su repositorio de Andes Market (versión 2 del código),
  con Docker Desktop abierto:

    Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
    .\lab\observabilidad\preparar.ps1

  Hace lo que en clase toma más tiempo y lo comprueba:
    1. Revisa Docker Desktop y la memoria disponible.
    2. Descarga el stack de observabilidad (Loki, Alloy, Prometheus, Grafana: ~1,2 GB).
    3. Descarga y construye Andes Market (la primera vez, de 10 a 20 minutos).
    4. Levanta todo, comprueba que la tienda responde y que sus logs llegan a Loki, y lo vuelve a apagar.
  Funciona con Windows PowerShell 5.1 y con PowerShell 7.

    .\lab\observabilidad\preparar.ps1 -SinPrueba        solo descarga y construye (paso 4 omitido)
    .\lab\observabilidad\preparar.ps1 -DejarCorriendo   no apaga nada al terminar
#>
param([switch]$SinPrueba, [switch]$DejarCorriendo)
$ErrorActionPreference = 'Stop'
$raiz = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
Set-Location $raiz
$ProgressPreference = 'SilentlyContinue'
$obs = @('compose', '-p', 'obs', '-f', 'lab\observabilidad\docker-compose.yml')
$andes = @('compose', '-p', 'andes', '-f', 'docker-compose.yml', '-f', 'lab\observabilidad\docker-compose.andes-logs.yml')
$log = Join-Path $raiz ('preparar-sesion8-' + (Get-Date -Format 'yyyyMMdd-HHmm') + '.log')
Start-Transcript -Path $log | Out-Null
$resultados = New-Object System.Collections.ArrayList

function Nativo {
    $exe = $args[0]; $resto = @($args | Select-Object -Skip 1)
    if (-not (Get-Command $exe -ErrorAction SilentlyContinue)) { return [pscustomobject]@{ Codigo = 127; Salida = ''; Texto = "no se encontró $exe" } }
    $ant = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    $todo = @(& $exe @resto 2>&1); $codigo = $LASTEXITCODE
    $ErrorActionPreference = $ant
    $std = @($todo | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] } | ForEach-Object { "$_" })
    [pscustomobject]@{ Codigo = $codigo; Salida = ($std -join "`n"); Texto = (($todo | ForEach-Object { "$_" }) -join "`n") }
}
function Corto([string]$t) { $t = ($t -split "`n" | Select-Object -Last 6) -join ' · '; if ($t.Length -gt 400) { $t.Substring($t.Length - 400) } else { $t } }
function Paso([string]$id, [string]$nombre, [scriptblock]$bloque) {
    Write-Host ''
    Write-Host "── $id · $nombre" -ForegroundColor Cyan
    $t0 = Get-Date; $estado = 'OK'; $detalle = ''
    try {
        $r = @(& $bloque); $r = if ($r.Count -gt 0) { "$($r[-1])" } else { '' }
        if ($r.StartsWith('AVISO')) { $estado = 'AVISO'; $detalle = $r.Substring(5).Trim() } else { $detalle = $r }
    } catch { $estado = 'FALLA'; $detalle = $_.Exception.Message }
    $seg = [int]((Get-Date) - $t0).TotalSeconds
    $color = @{ 'OK' = 'Green'; 'AVISO' = 'Yellow'; 'FALLA' = 'Red' }[$estado]
    Write-Host ("   {0} ({1} s) {2}" -f $estado, $seg, $detalle) -ForegroundColor $color
    [void]$resultados.Add([pscustomobject]@{ Paso = $id; Estado = $estado; Prueba = $nombre; Detalle = $detalle })
}
function Exigir([bool]$c, [string]$m) { if (-not $c) { throw $m } }
function Esperar-Url([string]$url, [int]$segundos) {
    for ($i = 0; $i -lt $segundos; $i += 5) {
        try { $null = Invoke-WebRequest $url -UseBasicParsing -TimeoutSec 4; return $true } catch { Start-Sleep -Seconds 5 }
    }
    return $false
}

Write-Host "Preparación del laboratorio 8 · $(Get-Date -Format 'dd/MM/yyyy HH:mm') · PowerShell $($PSVersionTable.PSVersion)"
Write-Host "Repositorio: $raiz"

Paso 'P0' 'Repositorio en la versión 2 con los archivos de la sesión 8' {
    foreach ($f in 'docker-compose.yml', 'lab\observabilidad\docker-compose.yml', 'lab\observabilidad\docker-compose.andes-logs.yml', 'lab\observabilidad\simular-ataque.ps1') {
        Exigir (Test-Path (Join-Path $raiz $f)) "falta $f. Ejecute el script desde la raíz del repo (versión 2) y copie el zip de la sesión 8 encima"
    }
    'archivos encontrados'
}

Paso 'P1' 'Docker Desktop y memoria' {
    $v = Nativo docker version --format '{{.Server.Version}}'
    Exigir ($v.Codigo -eq 0) 'Docker no responde. Abra Docker Desktop y espere «Engine running».'
    $gb = [math]::Round([double](Nativo docker info --format '{{.MemTotal}}').Salida.Trim() / 1GB, 1)
    $otros = @((Nativo docker ps --format '{{.Names}}').Salida -split "`n" | Where-Object { $_ -match 'sonarqube|control-plane|headlamp' })
    $txt = "Docker $($v.Salida.Trim()) · $gb GB para Docker"
    if ($otros.Count -gt 0) { return "AVISO $txt. Están corriendo: $($otros -join ', '). Para la clase apáguelos (docker stop <nombre>; kind delete cluster --name <nombre>)" }
    if ($gb -lt 5.5) { return "AVISO ${txt}: Andes Market y el stack necesitan unos 4 GB. Suba la memoria de Docker o cierre programas" }
    $txt
}

Paso 'P2' 'Imágenes de observabilidad (~1,2 GB)' {
    $r = Nativo docker @obs pull
    Exigir ($r.Codigo -eq 0) "no se pudieron descargar: $(Corto $r.Texto)"
    'Loki, Alloy, Prometheus, blackbox y Grafana descargados'
}

Paso 'P3' 'Imágenes base de Andes Market (SQL Server, Azurite)' {
    $r = Nativo docker compose -p andes -f docker-compose.yml pull --ignore-buildable
    Exigir ($r.Codigo -eq 0) "no se pudieron descargar: $(Corto $r.Texto)"
    'descargadas'
}

Paso 'P4' 'Construir Andes Market (la primera vez tarda)' {
    Write-Host '   Construyendo los servicios .NET; puede tardar de 10 a 20 minutos la primera vez...'
    $r = Nativo docker compose -p andes -f docker-compose.yml build
    Exigir ($r.Codigo -eq 0) "la construcción falló: $(Corto $r.Texto)"
    'imágenes construidas'
}

if (-not $SinPrueba) {
    Paso 'P5' 'Levantar el stack de observabilidad' {
        $r = Nativo docker @obs up -d
        Exigir ($r.Codigo -eq 0) "no se levantó: $(Corto $r.Texto)"
        Exigir (Esperar-Url 'http://localhost:3000/api/health' 90) 'Grafana no respondió en http://localhost:3000'
        Exigir (Esperar-Url 'http://localhost:9090/-/ready' 60) 'Prometheus no respondió en http://localhost:9090'
        Exigir (Esperar-Url 'http://localhost:3100/ready' 90) 'Loki no respondió en http://localhost:3100'
        'Grafana, Prometheus y Loki en línea'
    }

    Paso 'P6' 'Levantar Andes Market con logs JSON' {
        $r = Nativo docker @andes up -d
        Exigir ($r.Codigo -eq 0) "no se levantó: $(Corto $r.Texto)"
        Exigir (Esperar-Url 'http://localhost:8081/health' 300) 'el gateway no respondió en http://localhost:8081/health en 5 minutos (docker compose -p andes ps; espere a que db-init termine)'
        Exigir (Esperar-Url 'http://localhost:8080' 60) 'la tienda no respondió en http://localhost:8080'
        'tienda en http://localhost:8080 y gateway sano'
    }

    Paso 'P7' 'Los logs de Andes llegan a Loki' {
        $servicios = @()
        for ($i = 0; $i -lt 12; $i++) {
            try { $servicios = @((Invoke-RestMethod 'http://localhost:3100/loki/api/v1/label/servicio/values' -TimeoutSec 5).data) } catch { }
            if ($servicios -contains 'gateway' -or $servicios -contains 'identity') { break }
            Start-Sleep -Seconds 5
        }
        Exigir ($servicios.Count -gt 0) 'Loki no tiene logs de Andes. Revise: docker logs obs-alloy-1 --tail 20 (en Docker Desktop: Settings > General > Use the WSL 2 based engine)'
        "Loki recibe logs de: $($servicios -join ', ')"
    }

    if (-not $DejarCorriendo) {
        Paso 'P8' 'Apagar (las imágenes y los datos quedan para la clase)' {
            $null = Nativo docker @andes stop
            $null = Nativo docker @obs stop
            'detenido. En la clase, D1 y D2 lo vuelven a levantar en segundos'
        }
    }
}

Write-Host ''
$resultados | Format-Table Paso, Estado, Prueba -AutoSize | Out-String | Write-Host
$fallas = @($resultados | Where-Object Estado -eq 'FALLA')
foreach ($x in @($resultados | Where-Object Estado -ne 'OK')) { Write-Host "[$($x.Estado)] $($x.Paso): $($x.Detalle)" -ForegroundColor $(if ($x.Estado -eq 'FALLA') { 'Red' } else { 'Yellow' }) }
if ($fallas.Count -eq 0) { Write-Host 'Listo para la clase.' -ForegroundColor Green }
else { Write-Host "Hay $($fallas.Count) problema(s). Corríjalo(s) y ejecute de nuevo el script, o envíe al docente: $log" -ForegroundColor Red }
Stop-Transcript | Out-Null

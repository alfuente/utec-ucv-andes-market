<#
.SYNOPSIS
  Demostración de la sesión 8: Falco detecta en tiempo de ejecución lo que ningún escáner del pipeline ve,
  y sus eventos entran a la misma observabilidad (Loki, Prometheus y Grafana).
  Curso DevSecOps UCV 2026 · (c) Alejandro Fuentes de la Hoz
.DESCRIPTION
  Desde la raíz del repo, con el stack «obs» y Andes Market arriba:

    .\lab\observabilidad\falco\demo-falco.ps1              levanta Falco y comprueba que su sonda cargó
    .\lab\observabilidad\falco\demo-falco.ps1 -Disparar    provoca eventos y muestra lo que Falco vio
    .\lab\observabilidad\falco\demo-falco.ps1 -Detener     apaga Falco

  Funciona con Windows PowerShell 5.1 y con PowerShell 7.
#>
param([switch]$Disparar, [switch]$Detener)
$ErrorActionPreference = 'Stop'
$raiz = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
Set-Location $raiz
$compose = @('compose', '-p', 'falco', '-f', 'lab\observabilidad\falco\docker-compose.yml')
$contenedor = 'falco-falco-1'

function Nativo {
    $exe = $args[0]; $resto = @($args | Select-Object -Skip 1)
    $ant = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    $todo = @(& $exe @resto 2>&1); $codigo = $LASTEXITCODE
    $ErrorActionPreference = $ant
    [pscustomobject]@{ Codigo = $codigo; Texto = (($todo | ForEach-Object { "$_" }) -join "`n") }
}
function Eventos([string]$desde) {
    # Lee las líneas JSON de Falco y las muestra como «prioridad · regla · detalle»
    $lineas = (Nativo docker logs --since $desde $contenedor).Texto -split "`n" | Where-Object { $_ -match '^\s*\{.*"rule"' }
    foreach ($l in $lineas) {
        try {
            $e = $l | ConvertFrom-Json
            $color = if ($e.priority -match 'Critical|Error|Alert|Emergency') { 'Red' } elseif ($e.priority -eq 'Warning') { 'Yellow' } else { 'Cyan' }
            Write-Host ("  {0,-8} {1}" -f $e.priority, $e.rule) -ForegroundColor $color
            Write-Host ("           {0}" -f $e.output)
        } catch { }
    }
    return @($lineas).Count
}

if ($Detener) {
    $null = Nativo docker @compose down
    Write-Host 'Falco detenido.'
    return
}

if (-not $Disparar) {
    $obs = (Nativo docker ps --filter 'label=com.docker.compose.project=obs' --format '{{.Names}}').Texto
    if ($obs -notmatch 'alloy') { throw 'El stack de observabilidad no está arriba: docker compose -p obs -f lab\observabilidad\docker-compose.yml up -d' }

    Write-Host 'Descargando las imágenes (Falco ~250 MB y alpine para los disparos)...'
    $null = Nativo docker pull falcosecurity/falco:0.44.1
    $null = Nativo docker pull alpine:3.20

    Write-Host 'Reiniciando Alloy para que tome el contador de Falco y Prometheus para la regla nueva...'
    $null = Nativo docker compose -p obs -f lab\observabilidad\docker-compose.yml restart alloy
    try { Invoke-RestMethod -Method Post 'http://localhost:9090/-/reload' | Out-Null } catch { $null = Nativo docker compose -p obs -f lab\observabilidad\docker-compose.yml restart prometheus }

    Write-Host 'Levantando Falco...'
    $r = Nativo docker @compose up -d
    if ($r.Codigo -ne 0) { throw "docker compose falló: $($r.Texto)" }

    $ok = $false
    for ($i = 0; $i -lt 24; $i++) {
        Start-Sleep -Seconds 5
        $estado = (Nativo docker inspect -f '{{.State.Running}}' $contenedor).Texto.Trim()
        $logs = (Nativo docker logs $contenedor).Texto
        if ($estado -ne 'true') { break }
        if ($logs -match "Opening 'syscall' source|Starting internal webserver|Loaded event sources") { $ok = $true; break }
    }
    if (-not $ok) {
        Write-Host ($logs -split "`n" | Select-Object -Last 20 | Out-String)
        Write-Host 'Falco no pudo cargar su sonda en el kernel de Docker Desktop.' -ForegroundColor Red
        Write-Host 'Plan B para la clase: muestre las capturas del ensayo y explique el flujo (evento -> Loki -> alerta).' -ForegroundColor Yellow
        exit 1
    }
    Write-Host 'Falco está observando todos los contenedores del equipo.' -ForegroundColor Green
    Write-Host 'Siguiente paso: .\lab\observabilidad\falco\demo-falco.ps1 -Disparar'
    return
}

# --- -Disparar: comportamientos que un atacante haría DENTRO de un contenedor ya desplegado
Write-Host '1) Un contenedor lee /etc/shadow (tres veces, separadas, para que la alerta de Prometheus vea el aumento)'
for ($i = 1; $i -le 3; $i++) {
    $null = Nativo docker run --rm alpine:3.20 cat /etc/shadow
    Write-Host "   intento $i"
    if ($i -lt 3) { Start-Sleep -Seconds 15 }
}
Start-Sleep -Seconds 3
Write-Host ''
Write-Host 'Lo que vio Falco:'
$n = Eventos '2m'
if ($n -eq 0) { Write-Host '  (sin eventos todavía: espere unos segundos y repita, o revise docker logs falco-falco-1)' -ForegroundColor Yellow }

Write-Host ''
Write-Host '2) Ahora hágalo usted en vivo: una consola dentro de identity, como haría un atacante:' -ForegroundColor Cyan
Write-Host '     docker exec -it andes-identity-1 sh'
Write-Host '     cat /etc/passwd'
Write-Host '     exit'
Write-Host '   Falco lo marca como «Terminal shell in container». Para verlo aquí:  docker logs --since 1m falco-falco-1'
Write-Host ''
Write-Host 'En Grafana (http://localhost:3000) > Explore > Loki:   {proyecto="falco"} | json'
Write-Host 'Alerta en Prometheus (http://localhost:9090/alerts):  FalcoComportamientoSospechoso'

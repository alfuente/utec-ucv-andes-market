<#
.SYNOPSIS
  Demostración de la sesión 8: buscar en Elastic los mismos eventos de seguridad que vimos en Loki y Grafana.
  Curso DevSecOps UCV 2026 · (c) Alejandro Fuentes de la Hoz
.DESCRIPTION
  Desde la raíz del repo, con Andes Market corriendo (y, mejor, después de simular-ataque.ps1):

    .\lab\observabilidad\elastic\demo-elastic.ps1            levanta Elasticsearch y Kibana, carga los logs y abre Kibana
    .\lab\observabilidad\elastic\demo-elastic.ps1 -SoloCargar vuelve a cargar los logs (Elastic ya arriba)
    .\lab\observabilidad\elastic\demo-elastic.ps1 -Detener    apaga Elastic y libera la memoria

  Lee los logs de los contenedores de Andes Market con «docker logs», los envía a Elasticsearch (índice andes-logs)
  y crea la vista de datos en Kibana. Funciona con Windows PowerShell 5.1 y con PowerShell 7.
#>
param([switch]$SoloCargar, [switch]$Detener, [string]$Desde = '3h')
$ErrorActionPreference = 'Stop'
$raiz = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
Set-Location $raiz
$ProgressPreference = 'SilentlyContinue'
$compose = @('compose', '-p', 'elastic', '-f', 'lab\observabilidad\elastic\docker-compose.yml')

function Nativo {
    $exe = $args[0]; $resto = @($args | Select-Object -Skip 1)
    $ant = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    $todo = @(& $exe @resto 2>&1); $codigo = $LASTEXITCODE
    $ErrorActionPreference = $ant
    $std = @($todo | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] } | ForEach-Object { "$_" })
    [pscustomobject]@{ Codigo = $codigo; Salida = $std; Texto = (($todo | ForEach-Object { "$_" }) -join "`n") }
}
function Esperar([string]$url, [int]$segundos, [string]$nombre) {
    Write-Host "Esperando a $nombre..." -NoNewline
    for ($i = 0; $i -lt $segundos; $i += 5) {
        try { $null = Invoke-WebRequest $url -UseBasicParsing -TimeoutSec 4; Write-Host ' listo.'; return } catch { Write-Host '.' -NoNewline; Start-Sleep -Seconds 5 }
    }
    throw "$nombre no respondió en $url después de $segundos s (docker compose -p elastic logs --tail 30)"
}

if ($Detener) {
    $null = Nativo docker @compose down
    Write-Host 'Elastic detenido (los datos quedan en el volumen; para borrarlos: docker compose -p elastic down -v).'
    return
}

if (-not $SoloCargar) {
    Write-Host 'Levantando Elasticsearch y Kibana (la primera vez descarga ~1,5 GB)...'
    $r = Nativo docker @compose up -d
    if ($r.Codigo -ne 0) { throw "docker compose falló: $($r.Texto)" }
}
Esperar 'http://localhost:9200' 180 'Elasticsearch'

# --- leer los logs de Andes Market y enviarlos en bloques
$contenedores = (Nativo docker ps --filter 'label=com.docker.compose.project=andes' --format '{{.Names}}').Salida | Where-Object { $_ }
if (-not $contenedores) { throw 'No hay contenedores de Andes Market corriendo (docker compose -p andes ps).' }
try { Invoke-RestMethod -Method Delete 'http://localhost:9200/andes-logs' | Out-Null } catch { }
$total = 0
foreach ($c in $contenedores) {
    $servicio = ($c -replace '^andes-', '') -replace '-\d+$', ''
    $lineas = (Nativo docker logs --timestamps --since $Desde $c).Texto -split "`n" | Where-Object { $_ -match '^\d{4}-\d\d-\d\dT' }
    $sb = New-Object System.Text.StringBuilder
    $n = 0
    foreach ($l in $lineas) {
        $i = $l.IndexOf(' ')
        $doc = [ordered]@{ '@timestamp' = $l.Substring(0, $i); servicio = $servicio; mensaje = $l.Substring($i + 1).Trim() }
        try {
            $j = $doc.mensaje | ConvertFrom-Json
            if ($j.LogLevel) { $doc.nivel = "$($j.LogLevel)" }
            if ($j.Category) { $doc.categoria = "$($j.Category)" }
            if ($j.Message) { $doc.mensaje = "$($j.Message)" }
        } catch { }
        [void]$sb.AppendLine('{"index":{"_index":"andes-logs"}}')
        [void]$sb.AppendLine(($doc | ConvertTo-Json -Compress))
        $n++
        if ($n % 1000 -eq 0) {
            $null = Invoke-RestMethod -Method Post 'http://localhost:9200/_bulk' -ContentType 'application/x-ndjson' -Body ([Text.Encoding]::UTF8.GetBytes($sb.ToString()))
            [void]$sb.Clear()
        }
    }
    if ($sb.Length -gt 0) {
        $null = Invoke-RestMethod -Method Post 'http://localhost:9200/_bulk' -ContentType 'application/x-ndjson' -Body ([Text.Encoding]::UTF8.GetBytes($sb.ToString()))
    }
    Write-Host ("  {0,-16} {1,6} líneas" -f $servicio, $n)
    $total += $n
}
$null = Invoke-RestMethod -Method Post 'http://localhost:9200/andes-logs/_refresh'
Write-Host "Cargadas $total líneas en el índice andes-logs."

# --- vista de datos en Kibana
Esperar 'http://localhost:5601/api/status' 240 'Kibana'
$vista = @{ data_view = @{ title = 'andes-logs'; name = 'Andes Market · logs'; timeFieldName = '@timestamp' }; override = $true } | ConvertTo-Json -Depth 4
try {
    $null = Invoke-RestMethod -Method Post 'http://localhost:5601/api/data_views/data_view' -Headers @{ 'kbn-xsrf' = 'true' } -ContentType 'application/json' -Body $vista
} catch { Write-Host "  (la vista de datos ya existía o no se pudo crear: créela en Stack Management > Data views con el patrón andes-logs)" -ForegroundColor Yellow }

Write-Host ''
Write-Host 'Kibana: http://localhost:5601/app/discover  (vista «Andes Market · logs», rango «Last 4 hours»)' -ForegroundColor Green
Write-Host 'Búsquedas para la demo (KQL, en la barra de Discover):'
Write-Host '  servicio : "identity" and mensaje : "Login fallido"          fuerza bruta (y las contraseñas a la vista)'
Write-Host '  servicio : "catalog" and nivel : "Error"                     inyección SQL'
Write-Host '  servicio : "orders" and mensaje : "admin"                    acceso al backoffice'
Write-Host '  servicio : "notifications" and mensaje : "169.254.169.254"   SSRF hacia los metadatos'
Write-Host 'Compare con la misma búsqueda en LogQL: {servicio="identity"} |= "Login fallido"'
Start-Process 'http://localhost:5601/app/discover'

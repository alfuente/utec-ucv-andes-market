<#
.SYNOPSIS
  Levanta DefectDojo con Docker Compose en la misma máquina del agente (o en otra alcanzable por los agentes).
  Versión bash equivalente: levantar-defectdojo.sh
  (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026

.DESCRIPTION
  Requiere Docker Desktop (o Docker Engine) y git.
  Uso: .\levantar-defectdojo.ps1 [-Version 3.4.201]     (use un release estable, no "latest")
  Variables opcionales: $env:DD_DIR (carpeta de instalación), $env:DD_PORT (puerto, por defecto 8800)
#>
[CmdletBinding()]
param([string]$Version = '3.4.201')
$ErrorActionPreference = 'Stop'

$dir = if ($env:DD_DIR) { $env:DD_DIR } else { Join-Path $HOME 'defectdojo' }
if (-not (Test-Path $dir)) {
    git clone --depth 1 --branch $Version https://github.com/DefectDojo/django-DefectDojo.git $dir
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo clonar DefectDojo.' }
}
Set-Location $dir
$env:DJANGO_VERSION = $Version
$env:NGINX_VERSION = $Version
if (-not $env:DD_PORT) { $env:DD_PORT = '8800' }   # 8080 lo usa Andes Market en el stage DAST

docker compose up -d
if ($LASTEXITCODE -ne 0) { throw 'docker compose up falló. ¿Está Docker en ejecución?' }

Write-Host 'Esperando la inicialización (puede tardar 3 a 5 minutos la primera vez)...'
for ($i = 0; $i -lt 60; $i++) {
    if ((docker compose logs initializer 2>$null) -match 'Admin password:') { break }
    Start-Sleep -Seconds 10
}
$ip = (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
       Where-Object { $_.IPAddress -notmatch '^(127\.|169\.254\.)' } | Select-Object -First 1).IPAddress
if (-not $ip) { $ip = 'localhost' }
Write-Host '------------------------------------------------------------------'
Write-Host "DefectDojo: http://${ip}:$($env:DD_PORT)   (usuario admin)"
$clave = (docker compose logs initializer) -match 'Admin password:'
if ($clave) { $clave } else { Write-Host "Busque la clave con: docker compose logs initializer | Select-String 'Admin password'" }
Write-Host 'API key v2: ingrese como admin → menú de usuario → API v2 Key. Úsela como defectdojo_token en Terraform.'
Write-Host 'Si los agentes son Microsoft-hosted, DefectDojo debe ser alcanzable desde internet (VM con IP pública'
Write-Host "restringida, o un túnel). Con agente propio en la misma máquina use DD_URL=http://localhost:$($env:DD_PORT)."
Write-Host "Con el agente en Docker (lab\agente-docker) use DD_URL=http://host.docker.internal:$($env:DD_PORT)."

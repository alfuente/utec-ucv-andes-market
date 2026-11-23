<#
.SYNOPSIS
  Levanta el agente de Azure Pipelines en Docker y espera a que quede «Online».
  Versión bash equivalente: levantar-agente.sh
  (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026
.DESCRIPTION
  Ejecútelo desde PowerShell de Windows (no desde WSL), con Docker Desktop abierto.
  .\lab\agente-docker\levantar-agente.ps1            levanta (pide los datos si no existe .env)
  .\lab\agente-docker\levantar-agente.ps1 detener    detiene y desregistra el agente
#>
param([string]$Accion = 'levantar')
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

if ($Accion -eq 'detener') {
    docker compose down
    Write-Host 'Agente detenido y desregistrado.'
    return
}

docker info *> $null
if ($LASTEXITCODE -ne 0) { throw 'Docker no está en ejecución. Abra Docker Desktop y reintente.' }

if (-not (Test-Path .env)) {
    $url = (Read-Host 'URL de su organización (https://dev.azure.com/<organizacion>)').TrimEnd('/')
    $sec = Read-Host 'PAT del agente (Agent Pools: Read & manage)' -AsSecureString
    $pat = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)).Trim()
    if ($pat.Length -lt 40) { throw "El PAT parece incompleto ($($pat.Length) caracteres). Cópielo de nuevo." }
    # Sin BOM y con saltos LF: docker compose lee el archivo tal cual
    $texto = "AZP_URL=$url`nAZP_TOKEN=$pat`nAZP_POOL=Andes-Lab`nAZP_AGENT_NAME=agente-docker`n"
    [IO.File]::WriteAllText((Join-Path $PSScriptRoot '.env'), $texto, (New-Object Text.UTF8Encoding $false))
}

docker compose up -d --build
if ($LASTEXITCODE -ne 0) { throw 'docker compose up falló.' }
Write-Host 'Esperando que el agente se registre (1 a 3 minutos la primera vez)...'
for ($i = 0; $i -lt 36; $i++) {
    $log = docker compose logs agente 2>$null
    if ($log -match 'Listening for Jobs') {
        Write-Host 'Listo: el agente está «Online». Verifíquelo en Organization settings → Agent pools → Andes-Lab → Agents.'
        return
    }
    if ($log -match 'ERROR:') { break }
    Start-Sleep -Seconds 5
}
docker compose logs --tail 30 agente
throw 'El agente no quedó en línea. Revise el mensaje de arriba (PAT, URL o nombre del pool).'

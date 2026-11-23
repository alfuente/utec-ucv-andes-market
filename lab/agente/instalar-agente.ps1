<#
.SYNOPSIS
  Instala el agente propio de Azure Pipelines desde Windows, dentro de WSL2 (Ubuntu), con Docker, kind y kubectl.
  Versión bash equivalente: instalar-agente.sh (este script la ejecuta dentro de WSL).
  (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026

.DESCRIPTION
  Por qué WSL2 y no un agente Windows nativo: el pipeline de seguridad usa pasos bash e imágenes Docker de Linux.
  Un agente Linux dentro de WSL2 corre el pipeline sin cambios.

  Uso (PowerShell como administrador la primera vez, para instalar WSL si falta):
    $env:AZP_URL   = 'https://dev.azure.com/<organizacion>'
    $env:AZP_TOKEN = '<PAT con alcance "Agent Pools (Read & manage)", vigencia corta>'
    .\instalar-agente.ps1 [-Nombre andes-lab-mi-pc] [-Cantidad 1] [-Distro Ubuntu-24.04]

  Si no define AZP_TOKEN, el script lo pide sin mostrarlo. La organización gratuita incluye 1 trabajo paralelo
  self-hosted con minutos ilimitados.
  Requisito en WSL: systemd habilitado (por defecto en Ubuntu 24.04 de la Microsoft Store) para que el agente
  quede como servicio.
#>
[CmdletBinding()]
param(
    [string]$Nombre = "andes-lab-$($env:COMPUTERNAME.ToLower())",
    [int]$Cantidad = 1,
    [string]$Distro = 'Ubuntu-24.04'
)
$ErrorActionPreference = 'Stop'
if (-not $IsWindows -and $PSVersionTable.PSEdition -eq 'Core') {
    throw 'Este script es para Windows. En Linux o macOS use instalar-agente.sh.'
}
if (-not $env:AZP_URL) { $env:AZP_URL = Read-Host 'URL de la organización (https://dev.azure.com/<organizacion>)' }
if (-not $env:AZP_TOKEN) {
    $seguro = Read-Host 'PAT del agente' -AsSecureString
    $env:AZP_TOKEN = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($seguro))
}
$pool = if ($env:AZP_POOL) { $env:AZP_POOL } else { 'Andes-Lab' }

Write-Host "== WSL2 y $Distro"
$distros = (wsl.exe --list --quiet 2>$null) -replace "`0", '' | Where-Object { $_ }
if ($distros -notcontains $Distro) {
    wsl.exe --install -d $Distro
    Write-Host "Se instaló $Distro. Ábralo una vez desde el menú Inicio para crear su usuario y vuelva a ejecutar este script."
    exit 0
}

# Ruta del script bash vista desde WSL (C:\... → /mnt/c/...)
$scriptBash = (Join-Path $PSScriptRoot 'instalar-agente.sh')
$rutaWsl = (wsl.exe -d $Distro wslpath -a ($scriptBash -replace '\\', '/')).Trim()

Write-Host "== Agente en WSL ($Distro), pool $pool"
# Las variables pasan a WSL con WSLENV sin quedar en la línea de comandos
$env:AZP_POOL = $pool
$env:WSLENV = 'AZP_URL/u:AZP_TOKEN/u:AZP_POOL/u'
try {
    wsl.exe -d $Distro -- bash -c "tr -d '\r' < '$rutaWsl' > /tmp/instalar-agente.sh && bash /tmp/instalar-agente.sh '$Nombre' $Cantidad"
    if ($LASTEXITCODE -ne 0) { throw "La instalación en WSL terminó con código $LASTEXITCODE." }
} finally {
    Remove-Item Env:AZP_TOKEN -ErrorAction SilentlyContinue
    $env:WSLENV = ''
}
Write-Host "Listo. Verifique el agente en Organization settings → Agent pools → $pool."
Write-Host 'Mantenga WSL encendido mientras corren los pipelines (por ejemplo, con una terminal de Ubuntu abierta).'

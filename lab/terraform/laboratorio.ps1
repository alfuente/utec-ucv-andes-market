<#
.SYNOPSIS
  Prepara, aplica y administra el laboratorio con Terraform (PowerShell 7 en Windows, macOS o Linux, o Azure Cloud Shell).
  Versión bash equivalente: laboratorio.sh
  (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026

.DESCRIPTION
  Uso (desde lab\terraform):
    .\laboratorio.ps1 verificar     herramientas, sesión de Azure, terraform.tfvars y secretos
    .\laboratorio.ps1 aplicar       terraform init + apply (crea o actualiza todo)
    .\laboratorio.ps1 gates-on      sesión 5: críticos y altos rompen el pipeline de todas las parejas
    .\laboratorio.ps1 gates-off     vuelve el quality gate a modo observación
    .\laboratorio.ps1 salidas       URL de DefectDojo, clave de admin, SSH y comandos de encendido
    .\laboratorio.ps1 destruir      borra todo al terminar el curso

  Secretos (si no están definidos, el script los pide sin mostrarlos en pantalla):
    $env:AZDO_ORG_SERVICE_URL        https://dev.azure.com/<organizacion>
    $env:AZDO_PERSONAL_ACCESS_TOKEN  PAT de Terraform (alcance completo, vigencia corta)
    $env:TF_VAR_agente_pat           PAT del agente (solo con crear_vm = true)
    $env:TF_VAR_defectdojo_token     API key v2 de DefectDojo (solo con crear_vm = false)
    $env:TF_VAR_repo_fuente_token    token de lectura del repositorio fuente (vacío si es público)

  Si Windows bloquea la ejecución:  Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('verificar', 'aplicar', 'gates-on', 'gates-off', 'salidas', 'destruir', 'ayuda')]
    [string]$Accion = 'ayuda'
)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

function Invoke-Terraform {
    & terraform @args
    if ($LASTEXITCODE -ne 0) { throw "terraform $($args -join ' ') terminó con código $LASTEXITCODE" }
}

function Read-Variable([string]$Nombre, [string]$Texto, [switch]$Secreto, [switch]$Opcional) {
    if ([Environment]::GetEnvironmentVariable($Nombre)) { return }
    if ($Secreto) {
        $valor = Read-Host -Prompt $Texto -MaskInput
    } else {
        $valor = Read-Host -Prompt $Texto
    }
    if (-not $valor -and -not $Opcional) { throw "Falta $Nombre." }
    [Environment]::SetEnvironmentVariable($Nombre, $valor, 'Process')
}

function Test-Laboratorio {
    foreach ($h in 'terraform', 'az') {
        if (-not (Get-Command $h -ErrorAction SilentlyContinue)) {
            throw "Falta '$h' en el PATH. En Windows: winget install Hashicorp.Terraform y winget install Microsoft.AzureCLI"
        }
    }
    (terraform version | Select-Object -First 1)
    az account show 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) { Write-Host 'Inicie sesión en Azure:'; az login | Out-Null }
    if (-not $env:ARM_SUBSCRIPTION_ID) { $env:ARM_SUBSCRIPTION_ID = (az account show --query id -o tsv) }
    Write-Host "Suscripción de Azure: $(az account show --query name -o tsv) ($env:ARM_SUBSCRIPTION_ID)"

    if (-not (Test-Path terraform.tfvars)) {
        Copy-Item terraform.tfvars.ejemplo terraform.tfvars
        Write-Host 'Se creó terraform.tfvars desde el ejemplo. Complételo (parejas, aprobador, ips_permitidas, ssh_clave_publica)'
        Write-Host 'y vuelva a ejecutar este comando.'
        exit 1
    }
    if (Select-String -Path terraform.tfvars -Pattern '<usuario-docente>|<su-|ejemplo\.com' -Quiet) {
        throw 'terraform.tfvars todavía tiene valores de ejemplo: revíselo antes de aplicar.'
    }
    Read-Variable AZDO_ORG_SERVICE_URL 'URL de la organización (https://dev.azure.com/<organizacion>)'
    Read-Variable AZDO_PERSONAL_ACCESS_TOKEN 'PAT de Terraform' -Secreto
    if (Select-String -Path terraform.tfvars -Pattern '^\s*crear_vm\s*=\s*false' -Quiet) {
        Write-Host 'Modo local (crear_vm = false): no se crea nada en Azure; DefectDojo y el agente corren en su equipo.'
        Read-Variable TF_VAR_defectdojo_token 'API key v2 de su DefectDojo local' -Secreto
    } else {
        if (Select-String -Path terraform.tfvars -Pattern 'AAAA\.\.\.' -Quiet) { throw 'Falta ssh_clave_publica en terraform.tfvars.' }
        Read-Variable TF_VAR_agente_pat 'PAT del agente (Agent Pools: Read & manage)' -Secreto
    }
    Read-Variable TF_VAR_repo_fuente_token 'Token del repositorio fuente (Enter si es público)' -Secreto -Opcional
    Write-Host 'Verificación completa.'
}

function Set-Gate([string]$Valor) {
    $contenido = Get-Content terraform.tfvars -Raw
    $patron = '(?m)^(\s*gate_activo\s*=\s*)(true|false)'
    if ($contenido -match $patron) {
        $contenido = [regex]::Replace($contenido, $patron, "`${1}$Valor")
    } else {
        $contenido = $contenido.TrimEnd() + "`ngate_activo = $Valor`n"
    }
    Set-Content -Path terraform.tfvars -Value $contenido -NoNewline -Encoding utf8
    Write-Host "gate_activo = $Valor en terraform.tfvars"
}

switch ($Accion) {
    'verificar' { Test-Laboratorio }
    'aplicar'   { Test-Laboratorio; Invoke-Terraform init -upgrade -input=false; Invoke-Terraform apply }
    'gates-on'  { Test-Laboratorio; Set-Gate 'true';  Invoke-Terraform apply '-target=azuredevops_variable_group.defectdojo' }
    'gates-off' { Test-Laboratorio; Set-Gate 'false'; Invoke-Terraform apply '-target=azuredevops_variable_group.defectdojo' }
    'salidas' {
        Invoke-Terraform output
        Write-Host "`nClave de admin de DefectDojo:"
        terraform output -raw defectdojo_clave_admin 2>$null
        if ($LASTEXITCODE -ne 0) { Write-Host '(no aplica: crear_vm = false)' } else { Write-Host '' }
    }
    'destruir'  { Test-Laboratorio; Invoke-Terraform destroy }
    default     { Get-Help $PSCommandPath -Detailed }
}

<#
.SYNOPSIS
  Descarga por adelantado las imágenes del pipeline y construye las de Andes Market (varios GB, 20 a 40 min).
  Versión bash equivalente: preparar-imagenes.sh
  (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026
#>
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..')
$lineas = Get-Content pipelines\seguridad.yml
$imagenes = @()
for ($i = 0; $i -lt $lineas.Count; $i++) {
    if ($lineas[$i] -match '^- name: IMG_') { $imagenes += ($lineas[$i + 1] -replace '^\s*value:\s*', '').Trim() }
}
$imagenes += 'mcr.microsoft.com/mssql/server:2022-latest', 'mcr.microsoft.com/azure-storage/azurite'
# Sesiones 5 y 6: SonarQube, su scanner y Terraform
$imagenes += 'sonarqube:community', 'sonarsource/sonar-scanner-cli:11', 'hashicorp/terraform:1.13'
foreach ($img in $imagenes) {
    Write-Host "== docker pull $img"
    docker pull $img
    if ($LASTEXITCODE -ne 0) { throw "No se pudo descargar $img" }
}
Write-Host '== Construyendo las 8 imágenes de Andes Market'
docker compose -p andes build
if ($LASTEXITCODE -ne 0) { throw 'docker compose build falló.' }
Write-Host 'Listo. La primera ejecución del pipeline será más rápida.'

<#
.SYNOPSIS
  Demostración de Snyk (plan gratuito) sobre Andes Market · sesión 8 · SOLO DEMO DEL DOCENTE
  Curso DevSecOps UCV 2026 · (c) Alejandro Fuentes de la Hoz
.DESCRIPTION
  Snyk es una herramienta comercial. Su plan gratuito está pensado para personas y equipos pequeños, tiene límites de
  pruebas por mes en repositorios privados y SUBE EL CÓDIGO a la nube de Snyk para analizarlo (Snyk Code). Por eso:
    - se usa solo sobre Andes Market (código ficticio), con la cuenta personal del docente;
    - no se usa sobre el código de una empresa sin autorización de seguridad de la información y de legal;
    - el token nunca se muestra en pantalla ni se guarda en el repositorio.

  Antes de la clase:  $env:SNYK_TOKEN = '<token de su cuenta en app.snyk.io > Account settings>'   (en esa ventana)
  Desde la raíz del repo:

    .\lab\snyk\demo-snyk.ps1             dependencias (Snyk Open Source) y código (Snyk Code), solo altos y críticos
    .\lab\snyk\demo-snyk.ps1 -SoloDependencias

  Funciona con Windows PowerShell 5.1 y con PowerShell 7. Usa la imagen oficial snyk/snyk:dotnet (trae el SDK de .NET).
#>
param([switch]$SoloDependencias)
$ErrorActionPreference = 'Stop'
$raiz = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
Set-Location $raiz
if (-not $env:SNYK_TOKEN) { throw 'Falta $env:SNYK_TOKEN en esta ventana (app.snyk.io > Account settings > Auth Token). No lo escriba en pantalla compartida.' }

$imagen = 'snyk/snyk:dotnet'
Write-Host "Descargando $imagen (trae el SDK de .NET; la primera vez tarda)..."
docker pull $imagen | Out-Null

# Sin comillas dobles dentro del comando: Windows PowerShell 5.1 las pierde al pasarlas a un programa externo.
$comandos = 'dotnet restore src/AndesMarket.sln > /dev/null && snyk test --all-projects --severity-threshold=high ; echo == salida de snyk test: $?'
if (-not $SoloDependencias) {
    $comandos += ' ; echo ; echo ===== Snyk Code SAST ===== ; snyk code test --severity-threshold=high ; echo == salida de snyk code test: $?'
}

Write-Host ''
Write-Host '===== Snyk Open Source (dependencias NuGet) =====' -ForegroundColor Cyan
$ant = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
docker run --rm -e SNYK_TOKEN -v "${raiz}:/project" -w /project --entrypoint sh $imagen -c $comandos 2>&1 | ForEach-Object { "$_" }
$ErrorActionPreference = $ant

Write-Host ''
Write-Host 'Compare con lo que ya tiene el pipeline sin licencias:' -ForegroundColor Green
Write-Host '  dependencias -> capa 3 (Trivy y auditoría de NuGet) · código -> capa 2 (Semgrep) y SonarQube'
Write-Host 'Preguntas: ¿encontró lo mismo? ¿qué agrega la versión comercial (priorización, PR automáticos)? ¿dónde queda el código?'

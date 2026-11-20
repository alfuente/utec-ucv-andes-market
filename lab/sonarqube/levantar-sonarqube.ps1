<#
.SYNOPSIS
  Levanta SonarQube Community Build en Docker y lo deja configurado para el pipeline del curso.
  Versión bash equivalente: levantar-sonarqube.sh
  (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026
.DESCRIPTION
  Ejecútelo desde PowerShell de Windows, con Docker Desktop abierto:
  .\lab\sonarqube\levantar-sonarqube.ps1                 proyecto «andes-market»
  .\lab\sonarqube\levantar-sonarqube.ps1 mi-modulo       otro nombre de proyecto
#>
param([string]$Proyecto = 'andes-market')
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
docker info *> $null
if ($LASTEXITCODE -ne 0) { throw 'Docker no está en ejecución. Abra Docker Desktop y reintente.' }
docker compose up -d
if ($LASTEXITCODE -ne 0) { throw 'docker compose up falló.' }
$py = if (Get-Command python3 -ErrorAction SilentlyContinue) { 'python3' } else { 'python' }
& $py configurar-sonarqube.py $Proyecto

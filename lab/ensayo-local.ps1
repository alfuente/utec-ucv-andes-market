<#
.SYNOPSIS
  Ensayo local: corre las mismas capas del pipeline de seguridad en su equipo, sin Azure DevOps.
  Versión bash equivalente: ensayo-local.sh
  (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026

.DESCRIPTION
  Sirve para probar todo antes de clase y para mostrar los hallazgos si Azure DevOps falla.
  Requiere Docker Desktop en ejecución y git. Python 3 es opcional (solo para mostrar el quality gate).

  Uso (desde la raíz del repositorio):  .\lab\ensayo-local.ps1 [-SinDast]
  Opcional, para subir a DefectDojo:
    $env:DD_URL = 'http://localhost:8800'; $env:DD_TOKEN = '<api key>'; $env:DD_PRODUCTO = 'andes-demo'
  Opcional, para ver qué rompería el pipeline con el gate activo:  $env:GATE = '1'
#>
#Requires -Version 7.0
[CmdletBinding()]
param([switch]$SinDast)
$ErrorActionPreference = 'Continue'
Set-Location (Resolve-Path (Join-Path $PSScriptRoot '..'))
$src = (Get-Location).Path
$res = Join-Path $src '.resultados-ensayo'
New-Item -ItemType Directory -Force -Path $res | Out-Null
# En Linux y macOS los contenedores escriben con su usuario; en Windows (Docker Desktop) no hace falta
$u = if ($IsWindows) { @() } else { @('-u', "$(id -u):$(id -g)") }

# Versiones de las imágenes: las mismas que fija pipelines/seguridad.yml
$yml = Get-Content pipelines/seguridad.yml -Raw
function V([string]$nombre) {
    $m = [regex]::Match($yml, "(?m)^-\s*name:\s*$nombre\s*\r?\n\s*value:\s*(\S+)")
    if (-not $m.Success) { throw "No se encontró $nombre en pipelines/seguridad.yml" }
    $m.Groups[1].Value
}
$python = @('python3', 'python', 'py') | Where-Object { Get-Command $_ -ErrorAction SilentlyContinue } | Select-Object -First 1
function Sube { & (Join-Path $src 'pipelines/scripts/subir-defectdojo.ps1') @args }
function Gate {
    if (-not $python) { Write-Host '(sin Python: se omite el quality gate)'; return }
    if (-not $env:GATE) { $env:GATE = '0' }
    & $python pipelines/scripts/gate.py @args
}
function Paso([string]$t) { Write-Host "`n================ $t" -ForegroundColor Cyan }

Paso '1 · Secretos (Gitleaks)'
docker run --rm @u -v "${src}:/repo" -v "${res}:/res" (V IMG_GITLEAKS) git /repo --redact --report-format json --report-path /res/gitleaks.json --exit-code 0
Sube 'Gitleaks Scan' "$res/gitleaks.json" 'Gitleaks'
Gate gitleaks "$res/gitleaks.json"

Paso '2 · SAST (Semgrep)'
docker run --rm @u -e HOME=/tmp -v "${src}:/src" -v "${res}:/res" -w /src (V IMG_SEMGREP) `
    semgrep scan --config p/csharp --config p/owasp-top-ten --metrics off --json-output /res/semgrep.json --sarif-output /res/semgrep.sarif
Sube 'Semgrep JSON Report' "$res/semgrep.json" 'Semgrep'
Gate semgrep "$res/semgrep.json"

Paso '3 · SCA (dotnet restore + Trivy fs)'
docker run --rm @u -e HOME=/tmp -e DOTNET_CLI_HOME=/tmp -v "${src}:/src" -w /src (V IMG_DOTNET_SDK) `
    bash -c 'dotnet restore src/AndesMarket.sln --use-lock-file >/dev/null && dotnet list src/AndesMarket.sln package --vulnerable --include-transitive'
docker run --rm -v "${src}:/src:ro" -v "${res}:/res" (V IMG_TRIVY) fs /src --scanners vuln --format json --output /res/trivy-dependencias.json
Sube 'Trivy Scan' "$res/trivy-dependencias.json" 'Trivy dependencias'
Gate trivy "$res/trivy-dependencias.json"

Paso '4 · Contenedores (Hadolint + Trivy image)'
$dockerfiles = git ls-files '*Dockerfile'
docker run --rm -v "${src}:/src:ro" -w /src (V IMG_HADOLINT) hadolint --format json --failure-threshold none @dockerfiles |
    Set-Content -Path "$res/hadolint.json" -Encoding utf8
Sube 'Hadolint Dockerfile check' "$res/hadolint.json" 'Hadolint'
docker run --rm -v "${src}:/src:ro" -v "${res}:/res" (V IMG_TRIVY) config /src/src --format json --output /res/trivy-dockerfiles.json
Sube 'Trivy Scan' "$res/trivy-dockerfiles.json" 'Trivy Dockerfiles'
Gate trivy-config "$res/trivy-dockerfiles.json"
docker compose -p andes build
foreach ($svc in 'web', 'gateway', 'identity', 'catalog', 'orders', 'payments', 'documents', 'notifications') {
    docker run --rm -v /var/run/docker.sock:/var/run/docker.sock -v "${res}:/res" (V IMG_TRIVY) image --format json --output "/res/trivy-imagen-$svc.json" "andes-$svc"
    Sube 'Trivy Scan' "$res/trivy-imagen-$svc.json" "Trivy imagen $svc"
}

Paso '5 · Kubernetes (Trivy config + Kubescape)'
docker run --rm -v "${src}:/src:ro" -v "${res}:/res" (V IMG_TRIVY) config /src/deploy/k8s --format json --output /res/trivy-k8s.json
docker run --rm -v "${src}:/src:ro" (V IMG_TRIVY) config /src/deploy/k8s --severity HIGH,CRITICAL
Sube 'Trivy Scan' "$res/trivy-k8s.json" 'Trivy Kubernetes'
Gate trivy-config "$res/trivy-k8s.json"
docker run --rm @u -e HOME=/tmp -v "${src}:/src:ro" -v "${res}:/res" (V IMG_KUBESCAPE) scan framework nsa,mitre /src/deploy/k8s --format json --output /res/kubescape.json
Sube 'Kubescape JSON Importer' "$res/kubescape.json" 'Kubescape'

Paso '6 · IaC de Azure, introducción (Checkov)'
docker run --rm @u -v "${src}:/src:ro" -v "${res}:/res" -w /src (V IMG_CHECKOV) `
    -d deploy/infra -f pipelines/original/azure-pipelines.yml --framework bicep azure_pipelines -o cli -o json --output-file-path /res --soft-fail --compact
Sube 'Checkov Scan' "$res/results_json.json" 'Checkov IaC'

if (-not $SinDast) {
    Paso '7 · DAST (Andes Market efímero + ZAP baseline)'
    docker compose -p andes up -d --build
    for ($i = 0; $i -lt 60; $i++) {
        try { Invoke-WebRequest http://localhost:8080/health -UseBasicParsing -TimeoutSec 5 | Out-Null; break } catch { Start-Sleep -Seconds 5 }
    }
    docker run --rm --network andes_default -v "${res}:/zap/wrk:rw" (V IMG_ZAP) zap-baseline.py -t http://web:8080 -x zap.xml -J zap.json -r zap.html -I
    Sube 'ZAP Scan' "$res/zap.xml" 'ZAP baseline'
    Gate zap "$res/zap.json"
    docker compose -p andes down -v --remove-orphans
}

Paso "Resultados en $res"
Get-ChildItem $res -Name

<#
.SYNOPSIS
  Crea un clúster kind, construye las imágenes de Andes Market, las carga en el clúster y aplica los
  manifiestos de deploy/k8s (con sus fallas) adaptados por deploy/kind.
  Versión bash equivalente: desplegar.sh
  (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026

.DESCRIPTION
  Requiere Docker Desktop en ejecución. Descarga kind y kubectl si no están en el PATH.
  Uso (desde la raíz del repo):  .\deploy\kind\desplegar.ps1
  Web: kubectl -n andes-market port-forward svc/web 8080:8080
#>
$ErrorActionPreference = 'Stop'
Set-Location (Resolve-Path (Join-Path $PSScriptRoot '..\..'))
$cluster        = if ($env:CLUSTER) { $env:CLUSTER } else { 'andes-lab' }
$kindVersion    = if ($env:KIND_VERSION) { $env:KIND_VERSION } else { 'v0.32.0' }
$kubectlVersion = if ($env:KUBECTL_VERSION) { $env:KUBECTL_VERSION } else { 'v1.34.1' }

function Invoke-Nativo { & $args[0] @($args | Select-Object -Skip 1); if ($LASTEXITCODE -ne 0) { throw "$($args -join ' ') falló ($LASTEXITCODE)" } }

# kind y kubectl en una carpeta propia agregada al PATH de esta sesión
$bin = Join-Path $HOME '.local\bin'
New-Item -ItemType Directory -Force -Path $bin | Out-Null
$env:PATH = "$bin$([IO.Path]::PathSeparator)$env:PATH"
# Windows PowerShell 5.1 no define $IsWindows: se usa también $env:OS
$enWindows = $IsWindows -or ($env:OS -eq 'Windows_NT')
if ($enWindows) { $so = 'windows'; $ext = '.exe' } elseif ($IsMacOS) { $so = 'darwin'; $ext = '' } else { $so = 'linux'; $ext = '' }
$arq = if ([Runtime.InteropServices.RuntimeInformation]::OSArchitecture -eq 'Arm64') { 'arm64' } else { 'amd64' }
if (-not (Get-Command kind -ErrorAction SilentlyContinue)) {
    Invoke-WebRequest "https://kind.sigs.k8s.io/dl/$kindVersion/kind-$so-$arq" -OutFile (Join-Path $bin "kind$ext") -UseBasicParsing
}
if (-not (Get-Command kubectl -ErrorAction SilentlyContinue)) {
    Invoke-WebRequest "https://dl.k8s.io/release/$kubectlVersion/bin/$so/$arq/kubectl$ext" -OutFile (Join-Path $bin "kubectl$ext") -UseBasicParsing
}
if (-not $enWindows) { chmod +x (Join-Path $bin 'kind') (Join-Path $bin 'kubectl') }

# PowerShell 5.1 con 'Stop' convierte en error lo que kind escribe en stderr («No kind clusters found»)
$ErrorActionPreference = 'Continue'; $clusters = @(kind get clusters 2>$null); $ErrorActionPreference = 'Stop'
if (-not ($clusters -contains $cluster)) {
    Invoke-Nativo kind create cluster --name $cluster --wait 120s
}

Invoke-Nativo docker compose -p andes build
foreach ($svc in 'web', 'gateway', 'identity', 'catalog', 'orders', 'payments', 'documents', 'notifications') {
    Invoke-Nativo docker tag "andes-$svc" "andes-${svc}:kind"
    Invoke-Nativo kind load docker-image "andes-${svc}:kind" --name $cluster
}

Copy-Item db/init.sql deploy/kind/init.sql -Force
try {
    $manifiestos = kubectl kustomize --load-restrictor LoadRestrictionsNone deploy/kind
    if ($LASTEXITCODE -ne 0) { throw 'kubectl kustomize falló' }
    $manifiestos | kubectl apply -f -
} finally {
    Remove-Item deploy/kind/init.sql -ErrorAction SilentlyContinue
}

kubectl -n andes-market wait --for=condition=complete job/carga-inicial-bd --timeout=600s
kubectl -n andes-market rollout status deploy/web --timeout=300s
kubectl -n andes-market get pods -o wide
Write-Host 'Listo. Para abrir la tienda: kubectl -n andes-market port-forward svc/web 8080:8080'

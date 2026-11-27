<#
.SYNOPSIS
  Laboratorio Guestbook · curso DevSecOps UCV 2026 · (c) Alejandro Fuentes de la Hoz
  Crea el clúster kind «guestbook», precarga las imágenes y despliega la versión ORIGINAL de la aplicación.
.DESCRIPTION
  Requiere Docker Desktop abierto. Descarga kind y kubectl si no están instalados. Ejecute desde esta carpeta:

    .\levantar.ps1              crea el clúster (si no existe) y despliega 1-original
    .\levantar.ps1 -Reiniciar   vuelve a la versión original (borra el namespace y lo despliega de nuevo)
    .\levantar.ps1 -Borrar      borra el clúster completo

  Después, en OTRA ventana de PowerShell:  kubectl -n guestbook port-forward svc/frontend 8080:80
  y abra http://localhost:8080
#>
param([switch]$Reiniciar, [switch]$Borrar)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
# PowerShell 5.1: TLS 1.2 para descargar (si no, «Could not create SSL/TLS secure channel») y sin barra de
# progreso (la hace 10 veces más lenta). -UseBasicParsing evita el error «Internet Explorer engine is not available».
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue'
$cluster = 'guestbook'
$kindVersion = 'v0.32.0'
$kubectlVersion = 'v1.34.1'
$imagenes = @('docker.io/redis:6.0.5',
              'us-docker.pkg.dev/google-samples/containers/gke/gb-redis-follower:v2',
              'us-docker.pkg.dev/google-samples/containers/gke/gb-frontend:v5')

function Test-Nativo {
    # Devuelve $true si el comando termina bien. Ignora lo que escribe en stderr (PowerShell 5.1 lo trataría como error).
    $anterior = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    $resto = @($args | Select-Object -Skip 1)
    & $args[0] @resto *> $null
    $ok = ($LASTEXITCODE -eq 0)
    $ErrorActionPreference = $anterior
    return $ok
}
function Invoke-Nativo {
    # En PowerShell 5.1, lo que un programa escribe en stderr (kind lo usa para su progreso) no debe cortar el script:
    # solo cuenta el código de salida.
    $anterior = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    $resto = @($args | Select-Object -Skip 1)
    & $args[0] @resto 2>&1 | ForEach-Object { Write-Host "$_" }
    $codigo = $LASTEXITCODE
    $ErrorActionPreference = $anterior
    if ($codigo -ne 0) { throw "$($args -join ' ') falló (código $codigo)" }
}

# --- kind y kubectl (en $HOME\.local\bin, solo para esta ventana)
$bin = Join-Path $HOME '.local\bin'
New-Item -ItemType Directory -Force -Path $bin | Out-Null
$env:PATH = "$bin;$env:PATH"
# Solo sirven ejecutables .exe. Un archivo «kind» sin extensión (descargado a mano) hace que Windows pregunte con qué
# programa abrirlo: se ignora y se usa kind.exe. Los alias fijan la ruta exacta para el resto del script.
function Buscar-Exe([string]$nombre) {
    Get-Command $nombre -CommandType Application -All -ErrorAction SilentlyContinue |
        Where-Object { $_.Source -like '*.exe' } | Select-Object -First 1 -ExpandProperty Source
}
$kindExe = Buscar-Exe 'kind'
if (-not $kindExe) {
    Write-Host "Descargando kind $kindVersion..."
    $kindExe = Join-Path $bin 'kind.exe'
    Invoke-WebRequest "https://kind.sigs.k8s.io/dl/$kindVersion/kind-windows-amd64" -OutFile $kindExe -UseBasicParsing
}
$kubectlExe = Buscar-Exe 'kubectl'
if (-not $kubectlExe) {
    Write-Host "Descargando kubectl $kubectlVersion..."
    $kubectlExe = Join-Path $bin 'kubectl.exe'
    Invoke-WebRequest "https://dl.k8s.io/release/$kubectlVersion/bin/windows/amd64/kubectl.exe" -OutFile $kubectlExe -UseBasicParsing
}
Set-Alias -Name kind -Value $kindExe -Scope Script
Set-Alias -Name kubectl -Value $kubectlExe -Scope Script
foreach ($f in 'kind', 'kubectl') {
    $sinExt = Join-Path $bin $f
    if (Test-Path $sinExt -PathType Leaf) {
        Write-Host "AVISO: $sinExt no tiene extensión .exe y Windows no lo ejecuta. Bórrelo o renómbrelo a $f.exe." -ForegroundColor Yellow
    }
}
Write-Host "kind: $kindExe"
Write-Host "kubectl: $kubectlExe"
if (-not (Test-Nativo docker info)) { throw 'Docker no responde. Abra Docker Desktop y espere a que diga «Engine running».' }

if ($Borrar) {
    Invoke-Nativo kind delete cluster --name $cluster
    Write-Host 'Clúster borrado.' -ForegroundColor Green
    return
}

# Las NetworkPolicy de K4 solo se aplican con kind 0.24 o superior
$v = [regex]::Match(((kind version) -join ' '), 'v(\d+)\.(\d+)')
if ($v.Success -and [int]$v.Groups[1].Value -eq 0 -and [int]$v.Groups[2].Value -lt 24) {
    Write-Host "AVISO: su kind es $($v.Value). Las NetworkPolicy del paso K4 no se aplicarán: actualice kind (winget upgrade Kubernetes.kind)." -ForegroundColor Yellow
}

# --- clúster
$anterior = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
$clusters = @(kind get clusters 2>$null)
$ErrorActionPreference = $anterior
if (-not ($clusters -contains $cluster)) {
    Write-Host 'Creando el clúster kind «guestbook» (1 a 2 minutos)...'
    Invoke-Nativo kind create cluster --name $cluster --wait 120s
}
# Si el clúster ya existía (por ejemplo, de un intento anterior que se cortó), su contexto puede no estar en el
# kubeconfig: «no context exists with the name kind-guestbook». export kubeconfig lo vuelve a escribir.
Invoke-Nativo kind export kubeconfig --name $cluster
Invoke-Nativo kubectl config use-context "kind-$cluster"
if (-not (Test-Nativo kubectl get nodes)) {
    throw "El clúster «$cluster» existe pero no responde. Bórrelo y vuelva a crearlo: .\levantar.ps1 -Borrar  y luego  .\levantar.ps1"
}

# --- imágenes: se descargan una vez en su equipo y se copian al nodo (más rápido y sin límites de Docker Hub).
# Si la copia falla (pasa con Docker Desktop cuando usa el almacén de imágenes de containerd: «content digest ... not
# found»), no importa: el nodo descarga la imagen por su cuenta al desplegar.
foreach ($img in $imagenes) {
    Write-Host "Imagen $img"
    if (-not (Test-Nativo docker image inspect $img)) { Invoke-Nativo docker pull $img }
    if (-not (Test-Nativo kind load docker-image $img --name $cluster)) {
        Write-Host "  (no se pudo copiar al nodo; el clúster la descargará solo, puede tardar un poco más)" -ForegroundColor Yellow
    }
}

# --- aplicación original
if ($Reiniciar) {
    Write-Host 'Borrando el namespace guestbook para partir de nuevo...'
    Invoke-Nativo kubectl delete namespace guestbook --ignore-not-found --wait=true
}
Invoke-Nativo kubectl apply -f 1-original
foreach ($d in 'redis-leader', 'redis-follower', 'frontend') {
    Invoke-Nativo kubectl -n guestbook rollout status "deploy/$d" --timeout=300s
}
kubectl -n guestbook get pods -o wide

Write-Host ''
Write-Host 'Listo. En OTRA ventana de PowerShell ejecute:' -ForegroundColor Green
Write-Host '  kubectl -n guestbook port-forward svc/frontend 8080:80'
Write-Host 'y abra http://localhost:8080 . Deje esa ventana abierta mientras trabaja.'

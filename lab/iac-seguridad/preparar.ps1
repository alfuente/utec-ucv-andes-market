<#
.SYNOPSIS
  Preparación del laboratorio de la sesión 7 (IaC: de cero a Checkov) · curso DevSecOps UCV 2026
  (c) Alejandro Fuentes de la Hoz
.DESCRIPTION
  Ejecútelo ANTES de la clase, en la carpeta donde descomprimió el zip (la que tiene iac-basico, nube y politicas):

    Get-ChildItem -Recurse -File | Unblock-File
    Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
    .\preparar.ps1

  Hace todo lo que en clase toma más tiempo, y lo comprueba:
    1. Revisa Docker Desktop.
    2. Instala Terraform si no lo tiene (en su carpeta de usuario, sin permisos de administrador).
    3. Descarga las imágenes nginx y Checkov.
    4. Prueba Terraform de punta a punta con una COPIA de iac-basico (crea un nginx, lo abre y lo borra).
    5. Prueba Checkov sobre la carpeta nube.
  No modifica sus archivos del laboratorio. Funciona con Windows PowerShell 5.1 y con PowerShell 7.
  Si todo sale OK, en la clase solo tiene que seguir la guía.
#>
param([switch]$SinPruebaTerraform)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue'

$tfVersion = '1.14.5'
$imgNginx = 'nginx:1.27-alpine'
$imgCheckov = 'bridgecrew/checkov:3.3.29'
$bin = Join-Path $HOME '.local\bin'
$log = Join-Path $PSScriptRoot ('preparar-' + (Get-Date -Format 'yyyyMMdd-HHmm') + '.log')
Start-Transcript -Path $log | Out-Null
$resultados = New-Object System.Collections.ArrayList

function Nativo {
    # Ejecuta un programa sin que PowerShell 5.1 trate su salida de error como una falla. Devuelve salida y código.
    $exe = $args[0]; $resto = @($args | Select-Object -Skip 1)
    if (-not (Get-Command $exe -ErrorAction SilentlyContinue)) { return [pscustomobject]@{ Codigo = 127; Salida = ''; Texto = "no se encontró $exe" } }
    $ant = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    $todo = @(& $exe @resto 2>&1); $codigo = $LASTEXITCODE
    $ErrorActionPreference = $ant
    $std = @($todo | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] } | ForEach-Object { "$_" })
    [pscustomobject]@{ Codigo = $codigo; Salida = ($std -join "`n"); Texto = (($todo | ForEach-Object { "$_" }) -join "`n") }
}
function Paso([string]$id, [string]$nombre, [scriptblock]$bloque) {
    Write-Host ''
    Write-Host "── $id · $nombre" -ForegroundColor Cyan
    $t0 = Get-Date; $estado = 'OK'; $detalle = ''
    try {
        $r = @(& $bloque); $r = if ($r.Count -gt 0) { "$($r[-1])" } else { '' }
        if ($r.StartsWith('AVISO')) { $estado = 'AVISO'; $detalle = $r.Substring(5).Trim() } else { $detalle = $r }
    } catch { $estado = 'FALLA'; $detalle = $_.Exception.Message }
    $seg = [int]((Get-Date) - $t0).TotalSeconds
    $color = @{ 'OK' = 'Green'; 'AVISO' = 'Yellow'; 'FALLA' = 'Red' }[$estado]
    Write-Host ("   {0} ({1} s) {2}" -f $estado, $seg, $detalle) -ForegroundColor $color
    [void]$resultados.Add([pscustomobject]@{ Paso = $id; Estado = $estado; Prueba = $nombre; Detalle = $detalle })
}
function Exigir([bool]$c, [string]$m) { if (-not $c) { throw $m } }

Write-Host "Preparación del laboratorio 7 · $(Get-Date -Format 'dd/MM/yyyy HH:mm') · PowerShell $($PSVersionTable.PSVersion)"

Paso 'P0' 'Carpetas del laboratorio' {
    foreach ($c in 'iac-basico', 'nube', 'politicas') { Exigir (Test-Path (Join-Path $PSScriptRoot $c)) "falta la carpeta ${c}: ejecute el script donde descomprimió el zip" }
    "iac-basico, nube y politicas en $PSScriptRoot"
}

Paso 'P1' 'Docker Desktop' {
    $v = Nativo docker version --format '{{.Server.Version}}'
    Exigir ($v.Codigo -eq 0) 'Docker no responde. Abra Docker Desktop y espere «Engine running»; después ejecute de nuevo este script.'
    $i = Nativo docker info --format '{{.MemTotal}}'
    $gb = [math]::Round([double]$i.Salida.Trim() / 1GB, 1)
    if ($gb -lt 4) { "AVISO Docker $($v.Salida.Trim()) con solo $gb GB de memoria: cierre otros programas durante la clase" }
    else { "Docker $($v.Salida.Trim()) · $gb GB de memoria" }
}

Paso 'P2' 'Terraform' {
    $tf = Get-Command terraform -CommandType Application -All -ErrorAction SilentlyContinue | Where-Object { $_.Source -like '*.exe' } | Select-Object -First 1
    if (-not $tf) {
        Write-Host "   Terraform no está instalado: descargando la versión $tfVersion (unos 30 MB)..."
        New-Item -ItemType Directory -Force -Path $bin | Out-Null
        $zip = Join-Path $env:TEMP "terraform_$tfVersion.zip"
        Invoke-WebRequest "https://releases.hashicorp.com/terraform/$tfVersion/terraform_${tfVersion}_windows_amd64.zip" -OutFile $zip -UseBasicParsing
        Expand-Archive -Path $zip -DestinationPath $bin -Force
        Remove-Item $zip -Force -ErrorAction SilentlyContinue
        # Para que «terraform» funcione también en las ventanas que abra después (en la clase)
        $pathUsuario = [Environment]::GetEnvironmentVariable('Path', 'User')
        if (-not (($pathUsuario -split ';') -contains $bin)) {
            [Environment]::SetEnvironmentVariable('Path', ($bin + ';' + $pathUsuario).TrimEnd(';'), 'User')
            Write-Host "   Agregué $bin a su PATH de usuario (vale para las ventanas nuevas)."
        }
        $env:PATH = "$bin;$env:PATH"
        $tf = Get-Command (Join-Path $bin 'terraform.exe')
    }
    Set-Alias -Name terraform -Value $tf.Source -Scope Script
    $v = Nativo terraform -version
    Exigir ($v.Codigo -eq 0) "terraform no se ejecuta: $($v.Texto)"
    "$(($v.Salida -split "`n")[0]) en $($tf.Source)"
}

Paso 'P3' 'Caché de proveedores de Terraform' {
    # Así el proveedor de Docker se descarga una vez ahora y en la clase «terraform init» es instantáneo.
    $cache = Join-Path $HOME '.terraform.d\plugin-cache'
    New-Item -ItemType Directory -Force -Path $cache | Out-Null
    if ([Environment]::GetEnvironmentVariable('TF_PLUGIN_CACHE_DIR', 'User') -ne $cache) {
        [Environment]::SetEnvironmentVariable('TF_PLUGIN_CACHE_DIR', $cache, 'User')
    }
    $env:TF_PLUGIN_CACHE_DIR = $cache
    "TF_PLUGIN_CACHE_DIR = $cache"
}

Paso 'P4' "Imagen $imgNginx" {
    $r = Nativo docker pull $imgNginx
    Exigir ($r.Codigo -eq 0) "no se pudo descargar $imgNginx (¿internet o límite de Docker Hub?): $($r.Texto)"
    'descargada'
}

Paso 'P5' "Imagen $imgCheckov (la más pesada)" {
    $r = Nativo docker pull $imgCheckov
    Exigir ($r.Codigo -eq 0) "no se pudo descargar ${imgCheckov}: $($r.Texto)"
    'descargada'
}

if (-not $SinPruebaTerraform) {
    Paso 'P6' 'Terraform de punta a punta (copia de prueba de iac-basico)' {
        # Trabaja en una copia con otro nombre de contenedor y otro puerto: su carpeta iac-basico queda intacta.
        $prueba = Join-Path $env:TEMP 'curso-iac-prueba'
        if (Test-Path $prueba) { Remove-Item $prueba -Recurse -Force }
        New-Item -ItemType Directory -Path $prueba | Out-Null
        $tfTexto = Get-Content (Join-Path $PSScriptRoot 'iac-basico\main.tf') -Raw
        $tfTexto = $tfTexto -replace '"curso-web"', '"curso-web-prueba"' -replace 'default\s*=\s*8081', 'default     = 18081'
        [IO.File]::WriteAllText((Join-Path $prueba 'main.tf'), $tfTexto)
        Push-Location $prueba
        try {
            $r = Nativo terraform init -input=false -no-color
            Exigir ($r.Codigo -eq 0) "terraform init falló (¿internet bloquea registry.terraform.io?): $($r.Texto)"
            $r = Nativo terraform apply -auto-approve -input=false -no-color
            Exigir ($r.Codigo -eq 0) "terraform apply falló: $($r.Texto)"
            $ok = $false
            for ($i = 0; $i -lt 10; $i++) {
                try { $null = Invoke-WebRequest 'http://localhost:18081' -UseBasicParsing -TimeoutSec 3; $ok = $true; break } catch { Start-Sleep -Seconds 1 }
            }
            $r2 = Nativo terraform plan -detailed-exitcode -input=false -no-color
            $r3 = Nativo terraform destroy -auto-approve -input=false -no-color
            Exigir $ok 'el nginx de prueba no respondió en http://localhost:18081'
            Exigir ($r3.Codigo -eq 0) "terraform destroy falló: $($r3.Texto)"
            if ($r2.Codigo -ne 0) { 'AVISO creó, abrió y borró el nginx, pero el segundo plan no dijo «No changes»' }
            else { 'init, apply, página en línea, plan sin cambios y destroy: todo bien' }
        } finally {
            Pop-Location
            $null = Nativo docker rm -f curso-web-prueba
            Remove-Item $prueba -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Paso 'P7' 'Checkov sobre la carpeta nube' {
    $r = Nativo docker run --rm -v "${PSScriptRoot}:/src" -w /src $imgCheckov -d nube --compact --quiet
    $fallidos = @($r.Salida -split "`n" | Where-Object { $_ -match 'FAILED for resource' }).Count
    Exigir ($fallidos -gt 0) "Checkov no mostró hallazgos (¿se ejecutó en la carpeta correcta?): $($r.Texto)"
    $p = Nativo docker run --rm -v "${PSScriptRoot}:/src" -w /src $imgCheckov -d iac-basico --external-checks-dir politicas --check 'CKV2_CURSO_1' --compact --quiet
    if ($p.Texto -notmatch 'CKV2_CURSO_1') { "AVISO Checkov encontró $fallidos problemas en nube, pero la política propia no apareció" }
    else { "Checkov encontró $fallidos problemas en nube y lee las políticas propias" }
}

Write-Host ''
$resultados | Format-Table Paso, Estado, Prueba -AutoSize | Out-String | Write-Host
$fallas = @($resultados | Where-Object Estado -eq 'FALLA')
foreach ($x in @($resultados | Where-Object Estado -ne 'OK')) { Write-Host "[$($x.Estado)] $($x.Paso): $($x.Detalle)" -ForegroundColor $(if ($x.Estado -eq 'FALLA') { 'Red' } else { 'Yellow' }) }
if ($fallas.Count -eq 0) {
    Write-Host 'Listo para la clase. Cierre esta ventana y abra una nueva antes de empezar (para que tome el PATH).' -ForegroundColor Green
} else {
    Write-Host "Hay $($fallas.Count) problema(s). Corríjalo(s) y ejecute de nuevo .\preparar.ps1, o envíe al docente el archivo:" -ForegroundColor Red
    Write-Host "  $log"
}
Stop-Transcript | Out-Null

<#
.SYNOPSIS
  Lleva la versión 2 del código del curso (SonarQube, sin DefectDojo) a su repositorio de Azure Repos.
  (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026
.DESCRIPTION
  Ejecútelo con PowerShell de Windows desde la carpeta donde descomprimió Andes_Market_repo_completo.zip:

    .\lab\actualizar-repo.ps1 -Destino C:\curso\mi-repo -Modo completo   Andes Market desde cero (recomendado)
    .\lab\actualizar-repo.ps1 -Destino C:\curso\mi-repo -Modo curso      Andes Market, conserva src\, db\ y deploy\k8s\
    .\lab\actualizar-repo.ps1 -Destino C:\curso\mi-repo -Modo kit        repo de su módulo: solo la carpeta seguridad-ci\

  -Destino es la carpeta de SU repositorio, clonado desde Azure Repos.
  El script crea la rama «curso/version-2», copia los archivos y hace un commit. No sube nada: el push y el
  pull request los hace usted. El pipeline de Azure DevOps no se toca, así que conserva su nombre.
  Conserva el pool de sus YAML y sus archivos locales (.env, .credenciales, terraform.tfvars).
#>
param(
    [Parameter(Mandatory = $true)][string]$Destino,
    [Parameter(Mandatory = $true)][ValidateSet('completo', 'curso', 'kit')][string]$Modo,
    [string]$Rama = 'curso/version-2'
)
$ErrorActionPreference = 'Stop'

function Invoke-Git {
    # git escribe avisos en stderr; con 'Stop', PowerShell 5.1 los trataría como errores
    $anterior = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $salida = & git -C $script:destino @args 2>&1 | ForEach-Object { "$_" }
    $codigo = $LASTEXITCODE
    $ErrorActionPreference = $anterior
    return [pscustomobject]@{ Codigo = $codigo; Salida = $salida }
}

# --- 1. Validaciones
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { throw 'No encuentro git. Instálelo con: winget install Git.Git' }
$origen = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (-not (Test-Path (Join-Path $origen 'seguridad-ci\capas\sonarqube.yml'))) {
    throw 'Ejecute el script desde la carpeta descomprimida de la versión 2 (la que tiene seguridad-ci\capas\sonarqube.yml).'
}
if (-not (Test-Path $Destino)) { throw "No existe la carpeta $Destino" }
$script:destino = (Resolve-Path $Destino).Path
if ($origen -eq $script:destino) {
    throw 'El destino es la misma carpeta del zip. Indique la carpeta de SU repositorio, clonado desde Azure Repos.'
}
if (-not (Test-Path (Join-Path $script:destino '.git'))) {
    throw "$script:destino no es un repositorio git. Clónelo primero desde Azure Repos (Repos > Clone)."
}
$r = Invoke-Git status --porcelain
if ($r.Codigo -ne 0) { throw "git status falló: $($r.Salida -join ' ')" }
if ($r.Salida) {
    throw "Su repo tiene cambios sin commit. Haga commit o descártelos y vuelva a ejecutar:`n$($r.Salida -join "`n")"
}
$r = Invoke-Git rev-parse --verify --quiet "refs/heads/$Rama"
if ($r.Codigo -eq 0) { throw "La rama $Rama ya existe en su repo. Bórrela con «git branch -D $Rama» o use -Rama otro-nombre." }
if ($Modo -eq 'kit' -and -not (Test-Path (Join-Path $script:destino 'seguridad-ci'))) {
    Write-Host 'Su repo no tiene la carpeta seguridad-ci: se agregará completa.' -ForegroundColor Yellow
}

$base = (Invoke-Git rev-parse --abbrev-ref HEAD).Salida -join ''
Write-Host "Repo:  $script:destino"
Write-Host "Base:  rama $base  ->  nueva rama $Rama"
Write-Host "Modo:  $Modo"

# --- 2. Recordar el pool de sus YAML (para no volver a Andes-Lab si usaba otro)
$yamls = @('pipelines\seguridad.yml', 'seguridad-ci\pipeline.yml', 'seguridad-ci\ejemplo-andes-market.yml',
           'seguridad-ci\pipeline-repo-aparte.yml', 'seguridad-ci\pipeline-base.yml')
$pools = @{}
foreach ($y in $yamls) {
    $ruta = Join-Path $script:destino $y
    if (Test-Path $ruta) {
        $m = [regex]::Match((Get-Content -Raw -Encoding UTF8 $ruta), '(?m)^pool:\s*\r?\n\s+(name|vmImage):\s*([^\s#]+)')
        if ($m.Success -and -not ($m.Groups[1].Value -eq 'name' -and $m.Groups[2].Value -eq 'Andes-Lab')) {
            $pools[$y] = "$($m.Groups[1].Value): $($m.Groups[2].Value)"
        }
    }
}

# --- 3. Respaldo de seguridad-ci (para recuperar sus PERSONALICE)
$respaldo = $null
$carpetaKit = Join-Path $script:destino 'seguridad-ci'
if (Test-Path $carpetaKit) {
    $respaldo = Join-Path (Split-Path $script:destino -Parent) ("seguridad-ci-anterior-" + (Get-Date -Format 'yyyyMMdd-HHmm'))
    Copy-Item -Recurse $carpetaKit $respaldo
}

# --- 4. Rama nueva y copia
$r = Invoke-Git checkout -b $Rama
if ($r.Codigo -ne 0) { throw "No se pudo crear la rama: $($r.Salida -join ' ')" }

$excluirCarpetas = @('.git', '.terraform', '.resultados-ensayo', '.scannerwork', '.sonar-sarif', 'bin', 'obj', '.vs')
$excluirArchivos = @('.env', '.credenciales', 'terraform.tfvars', '*.tfstate', '*.tfstate.*', 'tfplan')
function Copy-Espejo([string]$desde, [string]$hacia) {
    # /MIR deja la carpeta igual a la del zip; lo excluido no se copia ni se borra
    & robocopy $desde $hacia /MIR /R:1 /W:1 /NFL /NDL /NJH /NJS /NP /XD $excluirCarpetas /XF $excluirArchivos | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "robocopy falló copiando $desde (código $LASTEXITCODE)" }
}

switch ($Modo) {
    'completo' {
        Copy-Espejo $origen $script:destino
    }
    'curso' {
        foreach ($c in @('seguridad-ci', 'pipelines', 'lab', 'iac', 'deploy\kind')) {
            Copy-Espejo (Join-Path $origen $c) (Join-Path $script:destino $c)
        }
        foreach ($a in @('README.md', '.gitignore', '.gitattributes')) {
            Copy-Item -Force (Join-Path $origen $a) (Join-Path $script:destino $a)
        }
    }
    'kit' {
        Copy-Espejo (Join-Path $origen 'seguridad-ci') $carpetaKit
    }
}

# --- 5. Reponer el pool
$utf8 = New-Object System.Text.UTF8Encoding $false
foreach ($y in $pools.Keys) {
    $ruta = Join-Path $script:destino $y
    if (Test-Path $ruta) {
        $texto = [IO.File]::ReadAllText($ruta, $utf8)
        $nuevo = [regex]::Replace($texto, '(?m)^(pool:\s*\r?\n\s+)name:\s*Andes-Lab', ('${1}' + $pools[$y]))
        if ($nuevo -ne $texto) {
            [IO.File]::WriteAllText($ruta, $nuevo, $utf8)
            Write-Host "Pool repuesto en ${y}: $($pools[$y])"
        }
    }
}

# --- 6. Commit
$r = Invoke-Git add -A
if ($r.Codigo -ne 0) { throw "git add falló: $($r.Salida -join ' ')" }
$r = Invoke-Git status --porcelain
if (-not $r.Salida) {
    Write-Host 'Su repo ya estaba en la versión 2: no hay nada que cambiar.' -ForegroundColor Green
    Invoke-Git checkout $base | Out-Null
    Invoke-Git branch -D $Rama | Out-Null
    return
}
$resumen = Invoke-Git diff --cached --shortstat
$r = Invoke-Git commit -m "Curso DevSecOps: versión 2 del código (SonarQube, sin DefectDojo) · modo $Modo"
if ($r.Codigo -ne 0) {
    throw "git commit falló. Si pide su nombre, ejecute git config --global user.name ""Su Nombre"" y user.email, y repita el commit a mano en $script:destino.`n$($r.Salida -join "`n")"
}

Write-Host ''
Write-Host "Listo: commit en la rama $Rama ($($resumen.Salida -join ''))" -ForegroundColor Green
if ($respaldo) {
    Write-Host "Su carpeta seguridad-ci anterior quedó respaldada en: $respaldo"
}
if ($Modo -eq 'kit' -and $respaldo -and (Test-Path (Join-Path $respaldo 'pipeline.yml'))) {
    Write-Host ''
    Write-Host 'Vuelva a poner sus valores en seguridad-ci\pipeline.yml. Los que tenía antes:' -ForegroundColor Yellow
    Select-String -Path (Join-Path $respaldo 'pipeline.yml') -Pattern 'PERSONALICE' -Context 0, 3 |
        ForEach-Object { Write-Host "  línea $($_.LineNumber): $($_.Line.Trim())"; $_.Context.PostContext | ForEach-Object { Write-Host "      $_" } }
    Write-Host 'Haga esos cambios, luego: git add -A ; git commit -m "Personalización del kit"'
}
Write-Host ''
Write-Host 'Siguiente paso (desde la carpeta de su repo):'
Write-Host "  cd $script:destino"
Write-Host "  git push -u origin $Rama"
Write-Host "Después, en Azure Repos: Pull requests > New pull request > $Rama hacia main > Create > Complete."
Write-Host 'El pipeline conserva su nombre: sigue apuntando al mismo archivo YAML.'

<#
.SYNOPSIS
  Sube un reporte a DefectDojo con reimport-scan (crea producto y engagement si no existen).
  Versión bash equivalente: subir-defectdojo.sh (la que usa el pipeline en el agente Linux).
  (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026

.DESCRIPTION
  Uso: .\subir-defectdojo.ps1 "<scan_type>" <archivo> "<título del test>"
  Variables de entorno: DD_URL, DD_TOKEN, DD_PRODUCTO, DD_TIPO_PRODUCTO (opcional)
  Requiere PowerShell 7 (Invoke-RestMethod -Form). La carga nunca falla el proceso: solo advierte.
#>
param(
    [Parameter(Mandatory, Position = 0)][string]$ScanType,
    [Parameter(Mandatory, Position = 1)][string]$Archivo,
    [Parameter(Mandatory, Position = 2)][string]$Titulo
)

function Test-Vacio([string]$v) { -not $v -or $v.StartsWith('$(') }   # variable no definida en Azure Pipelines queda como "$(NOMBRE)"

if ((Test-Vacio $env:DD_URL) -or (Test-Vacio $env:DD_TOKEN)) {
    Write-Host "##vso[task.logissue type=warning]DefectDojo no está configurado (DD_URL y DD_TOKEN); no se sube $Titulo."
    exit 0
}
if (-not (Test-Path $Archivo) -or (Get-Item $Archivo).Length -eq 0) {
    Write-Host "##vso[task.logissue type=warning]No existe o está vacío: $Archivo"
    exit 0
}
$producto = if (Test-Vacio $env:DD_PRODUCTO) { 'andes-market' } else { $env:DD_PRODUCTO }
$tipo     = if (Test-Vacio $env:DD_TIPO_PRODUCTO) { 'Curso DevSecOps' } else { $env:DD_TIPO_PRODUCTO }
$rama     = if ($env:BUILD_SOURCEBRANCHNAME) { $env:BUILD_SOURCEBRANCHNAME } else { 'local' }

$form = @{
    scan_type           = $ScanType
    file                = Get-Item $Archivo
    product_type_name   = $tipo
    product_name        = $producto
    engagement_name     = "Pipeline $rama"
    test_title          = $Titulo
    auto_create_context = 'true'
    close_old_findings  = 'true'
    minimum_severity    = 'Info'
    build_id            = $(if ($env:BUILD_BUILDNUMBER) { $env:BUILD_BUILDNUMBER } else { 'local' })
    commit_hash         = "$env:BUILD_SOURCEVERSION"
    branch_tag          = $rama
}
try {
    Invoke-RestMethod -Method Post -Uri "$($env:DD_URL.TrimEnd('/'))/api/v2/reimport-scan/" `
        -Headers @{ Authorization = "Token $($env:DD_TOKEN)" } -Form $form | Out-Null
    Write-Host "DefectDojo: $Titulo cargado"
} catch {
    $codigo = $_.Exception.Response.StatusCode.value__
    Write-Host "##vso[task.logissue type=warning]DefectDojo respondió HTTP $codigo al cargar $Titulo"
    if ($_.ErrorDetails.Message) { $_.ErrorDetails.Message.Substring(0, [Math]::Min(600, $_.ErrorDetails.Message.Length)) }
}
exit 0   # la carga nunca rompe el pipeline: el gate lo deciden las herramientas

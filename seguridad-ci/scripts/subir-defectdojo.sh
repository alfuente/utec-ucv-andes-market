#!/usr/bin/env bash
# Sube un reporte a DefectDojo con reimport-scan (crea producto y engagement si no existen).
# Uso: subir-defectdojo.sh "<scan_type>" <archivo> "<título del test>"
# Variables de entorno: DD_URL, DD_TOKEN, DD_PRODUCTO, DD_TIPO_PRODUCTO (opcional)
set -uo pipefail
SCAN_TYPE="$1"; ARCHIVO="$2"; TITULO="$3"

vacio() { [ -z "${1:-}" ] || [[ "$1" == '$('* ]]; }   # variable no definida en Azure Pipelines queda como "$(NOMBRE)"
if vacio "${DD_URL:-}" || vacio "${DD_TOKEN:-}"; then
  echo "##vso[task.logissue type=warning]DefectDojo no está configurado (grupo de variables 'defectdojo'); no se sube ${TITULO}."
  exit 0
fi
if [ ! -s "$ARCHIVO" ]; then
  echo "##vso[task.logissue type=warning]No existe o está vacío: ${ARCHIVO}"
  exit 0
fi
PRODUCTO="${DD_PRODUCTO:-andes-market}"; vacio "$PRODUCTO" && PRODUCTO="andes-market"
TIPO="${DD_TIPO_PRODUCTO:-Curso DevSecOps}"; vacio "$TIPO" && TIPO="Curso DevSecOps"
RAMA="${BUILD_SOURCEBRANCHNAME:-local}"

codigo=$(curl -sS -o /tmp/dd-respuesta.json -w "%{http_code}" -X POST "${DD_URL%/}/api/v2/reimport-scan/" \
  -H "Authorization: Token ${DD_TOKEN}" \
  -F "scan_type=${SCAN_TYPE}" \
  -F "file=@${ARCHIVO}" \
  -F "product_type_name=${TIPO}" \
  -F "product_name=${PRODUCTO}" \
  -F "engagement_name=Pipeline ${RAMA}" \
  -F "test_title=${TITULO}" \
  -F "auto_create_context=true" \
  -F "close_old_findings=true" \
  -F "minimum_severity=Info" \
  -F "build_id=${BUILD_BUILDNUMBER:-local}" \
  -F "commit_hash=${BUILD_SOURCEVERSION:-}" \
  -F "branch_tag=${RAMA}")
if [[ "$codigo" =~ ^20 ]]; then
  echo "DefectDojo: ${TITULO} cargado (HTTP ${codigo})"
else
  echo "##vso[task.logissue type=warning]DefectDojo respondió HTTP ${codigo} al cargar ${TITULO}"
  head -c 600 /tmp/dd-respuesta.json; echo
fi
exit 0   # la carga nunca rompe el pipeline: el gate lo deciden las herramientas

#!/usr/bin/env bash
# Registra el agente en Azure DevOps y queda escuchando trabajos. Al detener el contenedor, lo desregistra.
# (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026
set -euo pipefail
: "${AZP_URL:?Falta AZP_URL (https://dev.azure.com/<organizacion>) en el archivo .env}"
: "${AZP_TOKEN:?Falta AZP_TOKEN (PAT con alcance Agent Pools: Read & manage) en el archivo .env}"
POOL="${AZP_POOL:-Andes-Lab}"
NOMBRE="${AZP_AGENT_NAME:-agente-docker}"
WORK="${AZP_WORK:-/tmp/azp/_work}"
mkdir -p "$WORK" "${HOME:-/root}"
cd /azp/agent

echo "== Docker del equipo"
if ! docker version --format '{{.Server.Version}}' >/dev/null 2>&1; then
  echo "ERROR: el contenedor no ve el Docker del equipo. Revise que Docker esté en ejecución y que se monte /var/run/docker.sock."
  exit 1
fi

if [ ! -x ./config.sh ]; then
  case "$(uname -m)" in
    x86_64) PLATAFORMA=linux-x64 ;;
    aarch64|arm64) PLATAFORMA=linux-arm64 ;;
    *) echo "Arquitectura no soportada: $(uname -m)"; exit 1 ;;
  esac
  echo "== Descargando el agente ($PLATAFORMA)"
  PAQUETES=$(curl -fsSL -u "user:${AZP_TOKEN}" -H "Accept: application/json" \
    "${AZP_URL%/}/_apis/distributedtask/packages/agent?platform=${PLATAFORMA}&top=1") || {
    echo "ERROR: Azure DevOps rechazó el PAT o la URL. Revise AZP_URL y que el PAT tenga Agent Pools (Read & manage)."; exit 1; }
  URL_AGENTE=$(echo "$PAQUETES" | jq -r '.value[0].downloadUrl')
  [ -n "$URL_AGENTE" ] && [ "$URL_AGENTE" != "null" ] || { echo "ERROR: no se encontró el paquete del agente."; exit 1; }
  curl -fsSL "$URL_AGENTE" | tar -xz
fi

desregistrar() {
  echo "== Desregistrando el agente"
  ./config.sh remove --unattended --auth pat --token "$AZP_TOKEN" || true
}

if [ ! -f .agent ]; then
  echo "== Registrando el agente «$NOMBRE» en el pool «$POOL»"
  ./config.sh --unattended --url "$AZP_URL" --auth pat --token "$AZP_TOKEN" \
    --pool "$POOL" --agent "$NOMBRE" --work "$WORK" --replace --acceptTeeEula
fi

trap 'desregistrar; exit 0' INT TERM
./run.sh "$@" &
wait $!

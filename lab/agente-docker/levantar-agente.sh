#!/usr/bin/env bash
# Levanta el agente de Azure Pipelines en Docker y espera a que quede «Online».
# Uso (desde la raíz del repo o desde esta carpeta):
#   lab/agente-docker/levantar-agente.sh            levanta (pide los datos si no existe .env)
#   lab/agente-docker/levantar-agente.sh detener    detiene y desregistra el agente
# (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026
set -euo pipefail
cd "$(dirname "$0")"

if [ "${1:-}" = "detener" ]; then
  docker compose down
  echo "Agente detenido y desregistrado."
  exit 0
fi

docker info >/dev/null 2>&1 || { echo "Docker no está en ejecución. Abra Docker Desktop (o inicie el servicio) y reintente."; exit 1; }

if [ ! -f .env ]; then
  read -r -p "URL de su organización (https://dev.azure.com/<organizacion>): " url
  read -r -s -p "PAT del agente (Agent Pools: Read & manage): " pat; echo
  pat="$(printf '%s' "$pat" | tr -d '[:space:]')"
  [ ${#pat} -ge 40 ] || { echo "El PAT parece incompleto (${#pat} caracteres). Cópielo de nuevo."; exit 1; }
  printf 'AZP_URL=%s\nAZP_TOKEN=%s\nAZP_POOL=Andes-Lab\nAZP_AGENT_NAME=agente-docker\n' "${url%/}" "$pat" > .env
  chmod 600 .env
fi

docker compose up -d --build
echo "Esperando que el agente se registre (1 a 3 minutos la primera vez)..."
for i in $(seq 1 36); do
  if docker compose logs agente 2>/dev/null | grep -q "Listening for Jobs"; then
    echo "Listo: el agente está «Online». Verifíquelo en Organization settings → Agent pools → Andes-Lab → Agents."
    exit 0
  fi
  if docker compose logs agente 2>/dev/null | grep -q "ERROR:"; then break; fi
  sleep 5
done
docker compose logs --tail 30 agente
echo "El agente no quedó en línea. Revise el mensaje de arriba (PAT, URL o nombre del pool)."
exit 1

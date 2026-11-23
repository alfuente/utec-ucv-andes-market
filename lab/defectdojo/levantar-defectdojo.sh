#!/usr/bin/env bash
# Levanta DefectDojo con Docker Compose en la misma máquina del agente (o en otra alcanzable por los agentes).
# (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026
#
# Uso: ./levantar-defectdojo.sh [version]      (por ejemplo 3.4.201; use un release estable, no "latest")
set -euo pipefail
VERSION="${1:-3.4.201}"
DIR="${DD_DIR:-$HOME/defectdojo}"
if [ ! -d "$DIR" ]; then
  git clone --depth 1 --branch "$VERSION" https://github.com/DefectDojo/django-DefectDojo.git "$DIR"
fi
cd "$DIR"
export DJANGO_VERSION="$VERSION" NGINX_VERSION="$VERSION"
export DD_PORT="${DD_PORT:-8800}"   # 8080 lo usa Andes Market en el stage DAST
docker compose up -d
echo "Esperando la inicialización (puede tardar 3 a 5 minutos la primera vez)..."
for i in $(seq 1 60); do
  docker compose logs initializer 2>/dev/null | grep -q "Admin password:" && break
  sleep 10
done
echo "------------------------------------------------------------------"
echo "DefectDojo: http://localhost:${DD_PORT}   (usuario admin)"
docker compose logs initializer | grep "Admin password:" || echo "Busque la clave con: docker compose logs initializer | grep 'Admin password'"
echo "API key v2: ingrese como admin → menú de usuario → API v2 Key. Úsela como defectdojo_token en Terraform."
echo "Si los agentes son Microsoft-hosted, DefectDojo debe ser alcanzable desde internet (VM con IP pública"
echo "restringida, o un túnel). Con agente instalado en la misma máquina use DD_URL=http://localhost:8800;"
echo "con el agente en Docker (lab/agente-docker) use DD_URL=http://host.docker.internal:8800."

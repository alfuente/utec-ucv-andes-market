#!/usr/bin/env bash
# Descarga por adelantado las imágenes del pipeline y construye las de Andes Market (varios GB, 20 a 40 min).
# Conviene correrlo con buena conexión, antes de la clase. Uso: lab/agente-docker/preparar-imagenes.sh
# (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026
set -euo pipefail
cd "$(dirname "$0")/../.."
# Imágenes fijadas en pipelines/seguridad.yml (IMG_*) y las de docker-compose.yml
mapfile -t IMAGENES < <(grep -A1 -E '^- name: IMG_' pipelines/seguridad.yml | awk '/value:/{print $2}')
IMAGENES+=(mcr.microsoft.com/mssql/server:2022-latest mcr.microsoft.com/azure-storage/azurite)
# Sesiones 5 y 6: SonarQube, su scanner y Terraform
IMAGENES+=(sonarqube:community sonarsource/sonar-scanner-cli:11 hashicorp/terraform:1.13)
for img in "${IMAGENES[@]}"; do
  echo "== docker pull $img"
  docker pull "$img"
done
echo "== Construyendo las 8 imágenes de Andes Market"
docker compose -p andes build
echo "Listo. Las imágenes quedan en la caché de Docker y la primera ejecución del pipeline será más rápida."

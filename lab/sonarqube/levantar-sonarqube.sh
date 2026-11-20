#!/usr/bin/env bash
# Levanta SonarQube Community Build en Docker y lo deja configurado para el pipeline del curso.
# Uso (desde la raíz del repo): lab/sonarqube/levantar-sonarqube.sh [clave-del-proyecto]
# (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026
set -euo pipefail
cd "$(dirname "$0")"
docker info >/dev/null 2>&1 || { echo "Docker no está en ejecución."; exit 1; }
docker compose up -d
python3 configurar-sonarqube.py "${1:-andes-market}"

#!/usr/bin/env bash
# Ensayo local: corre las mismas capas del pipeline de seguridad en su equipo, sin Azure DevOps.
# Sirve para probar todo antes de clase y para mostrar los hallazgos si Azure DevOps falla.
# (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026
#
# Uso (desde la raíz del repositorio):  lab/ensayo-local.sh [--sin-dast]
# Opcional: export DD_URL=http://localhost:8800 DD_TOKEN=<api key> DD_PRODUCTO=andes-demo  (sube a DefectDojo)
set -uo pipefail
cd "$(dirname "$0")/.."
SRC="$PWD"; RES="$SRC/.resultados-ensayo"; mkdir -p "$RES"; chmod 777 "$RES"
U="$(id -u):$(id -g)"
v() { python3 - "$1" <<'P'
import sys, yaml
d = yaml.safe_load(open("pipelines/seguridad.yml"))
for x in d["variables"]:
    if isinstance(x, dict) and x.get("name") == sys.argv[1]: print(x["value"])
P
}
sube() { DD_URL="${DD_URL:-}" DD_TOKEN="${DD_TOKEN:-}" pipelines/scripts/subir-defectdojo.sh "$@"; }
gate() { GATE="${GATE:-0}" python3 pipelines/scripts/gate.py "$@" || true; }   # GATE=1 muestra qué rompería el pipeline
paso() { echo; echo "================ $*"; }

paso "1 · Secretos (Gitleaks)"
docker run --rm -u "$U" -v "$SRC:/repo" -v "$RES:/res" "$(v IMG_GITLEAKS)" git /repo --redact --report-format json --report-path /res/gitleaks.json --exit-code 0
sube "Gitleaks Scan" "$RES/gitleaks.json" "Gitleaks"
gate gitleaks "$RES/gitleaks.json"

paso "2 · SAST (Semgrep)"
docker run --rm -u "$U" -e HOME=/tmp -v "$SRC:/src" -v "$RES:/res" -w /src "$(v IMG_SEMGREP)" \
  semgrep scan --config p/csharp --config p/owasp-top-ten --metrics off --json-output /res/semgrep.json --sarif-output /res/semgrep.sarif
sube "Semgrep JSON Report" "$RES/semgrep.json" "Semgrep"
gate semgrep "$RES/semgrep.json"

paso "3 · SCA (dotnet restore + Trivy fs)"
docker run --rm -u "$U" -e HOME=/tmp -e DOTNET_CLI_HOME=/tmp -v "$SRC:/src" -w /src "$(v IMG_DOTNET_SDK)" \
  bash -c 'dotnet restore src/AndesMarket.sln --use-lock-file >/dev/null && dotnet list src/AndesMarket.sln package --vulnerable --include-transitive'
docker run --rm -v "$SRC:/src:ro" -v "$RES:/res" "$(v IMG_TRIVY)" fs /src --scanners vuln --format json --output /res/trivy-dependencias.json
sube "Trivy Scan" "$RES/trivy-dependencias.json" "Trivy dependencias"
gate trivy "$RES/trivy-dependencias.json"

paso "4 · Contenedores (Hadolint + Trivy image)"
docker run --rm -v "$SRC:/src:ro" -w /src "$(v IMG_HADOLINT)" hadolint --format json --failure-threshold none $(git ls-files '*Dockerfile') > "$RES/hadolint.json"
sube "Hadolint Dockerfile check" "$RES/hadolint.json" "Hadolint"
docker run --rm -v "$SRC:/src:ro" -v "$RES:/res" "$(v IMG_TRIVY)" config /src/src --format json --output /res/trivy-dockerfiles.json
sube "Trivy Scan" "$RES/trivy-dockerfiles.json" "Trivy Dockerfiles"
gate trivy-config "$RES/trivy-dockerfiles.json"
docker compose -p andes build
for svc in web gateway identity catalog orders payments documents notifications; do
  docker run --rm -v /var/run/docker.sock:/var/run/docker.sock -v "$RES:/res" "$(v IMG_TRIVY)" image --format json --output "/res/trivy-imagen-$svc.json" "andes-$svc"
  sube "Trivy Scan" "$RES/trivy-imagen-$svc.json" "Trivy imagen $svc"
done

paso "5 · Kubernetes (Trivy config + Kubescape)"
docker run --rm -v "$SRC:/src:ro" -v "$RES:/res" "$(v IMG_TRIVY)" config /src/deploy/k8s --format json --output /res/trivy-k8s.json
docker run --rm -v "$SRC:/src:ro" "$(v IMG_TRIVY)" config /src/deploy/k8s --severity HIGH,CRITICAL
sube "Trivy Scan" "$RES/trivy-k8s.json" "Trivy Kubernetes"
gate trivy-config "$RES/trivy-k8s.json"
docker run --rm -u "$U" -e HOME=/tmp -v "$SRC:/src:ro" -v "$RES:/res" "$(v IMG_KUBESCAPE)" scan framework nsa,mitre /src/deploy/k8s --format json --output /res/kubescape.json || true
sube "Kubescape JSON Importer" "$RES/kubescape.json" "Kubescape"

paso "6 · IaC de Azure, introducción (Checkov)"
docker run --rm -u "$U" -v "$SRC:/src:ro" -v "$RES:/res" -w /src "$(v IMG_CHECKOV)" \
  -d deploy/infra -f pipelines/original/azure-pipelines.yml --framework bicep azure_pipelines -o cli -o json --output-file-path /res --soft-fail --compact
sube "Checkov Scan" "$RES/results_json.json" "Checkov IaC"

if [ "${1:-}" != "--sin-dast" ]; then
  paso "7 · DAST (Andes Market efímero + ZAP baseline)"
  docker compose -p andes up -d --build
  for i in $(seq 1 60); do curl -fsS http://localhost:8080/health >/dev/null 2>&1 && break; sleep 5; done
  docker run --rm --network andes_default -v "$RES:/zap/wrk:rw" "$(v IMG_ZAP)" zap-baseline.py -t http://web:8080 -x zap.xml -J zap.json -r zap.html -I
  sube "ZAP Scan" "$RES/zap.xml" "ZAP baseline"
  gate zap "$RES/zap.json"
  docker compose -p andes down -v --remove-orphans
fi

paso "Resultados en $RES"
ls -1 "$RES"

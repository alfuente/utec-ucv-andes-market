#!/usr/bin/env bash
# Instala un agente propio de Azure Pipelines en Ubuntu 22.04/24.04 (VM, servidor o WSL2), con Docker.
# Alternativa manual a lab/terraform (que crea la VM en Azure con todo instalado).
# (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026
#
# Uso:
#   export AZP_URL=https://dev.azure.com/<organizacion>
#   export AZP_TOKEN=<PAT con alcance "Agent Pools (Read & manage)", vigencia corta>
#   ./instalar-agente.sh [nombre-del-agente] [cantidad]
#
# La organización gratuita incluye 1 trabajo paralelo self-hosted con minutos ilimitados. Si registra más
# agentes, igual corre un pipeline a la vez salvo que compre más paralelismo.
set -euo pipefail
: "${AZP_URL:?Defina AZP_URL}"; : "${AZP_TOKEN:?Defina AZP_TOKEN}"
NOMBRE="${1:-andes-lab-$(hostname)}"
CANTIDAD="${2:-1}"
POOL="${AZP_POOL:-Andes-Lab}"
AGENT_VERSION="${AGENT_VERSION:-4.274.1}"   # revise la versión vigente en Organization settings → Agent pools → New agent
USUARIO="${SUDO_USER:-$USER}"

echo "== Docker"
if ! command -v docker >/dev/null; then
  sudo apt-get update -y
  sudo apt-get install -y ca-certificates curl
  sudo install -m 0755 -d /etc/apt/keyrings
  sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
    | sudo tee /etc/apt/sources.list.d/docker.list >/dev/null
  sudo apt-get update -y
  sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi
sudo usermod -aG docker "$USUARIO"
sudo apt-get install -y git curl jq python3 >/dev/null
# kind y kubectl: los usa el stage de despliegue (clúster efímero) y el laboratorio de la sesión 6
[ -x /usr/local/bin/kind ] || { sudo curl -fsSL -o /usr/local/bin/kind https://kind.sigs.k8s.io/dl/v0.32.0/kind-linux-amd64 && sudo chmod +x /usr/local/bin/kind; }
[ -x /usr/local/bin/kubectl ] || { sudo curl -fsSL -o /usr/local/bin/kubectl https://dl.k8s.io/release/v1.34.1/bin/linux/amd64/kubectl && sudo chmod +x /usr/local/bin/kubectl; }

for i in $(seq 1 "$CANTIDAD"); do
  n="$NOMBRE"; [ "$CANTIDAD" -gt 1 ] && n="$NOMBRE-$i"
  dir="$HOME/azagent/$n"
  echo "== Agente $n en $dir (pool $POOL)"
  mkdir -p "$dir" && cd "$dir"
  if [ ! -f config.sh ]; then
    curl -fsSL "https://download.agent.dev.azure.com/agent/${AGENT_VERSION}/vsts-agent-linux-x64-${AGENT_VERSION}.tar.gz" | tar -xz
  fi
  ./config.sh --unattended --url "$AZP_URL" --auth pat --token "$AZP_TOKEN" \
    --pool "$POOL" --agent "$n" --work _work --replace --acceptTeeEula
  sudo ./svc.sh install "$USUARIO"
  sudo ./svc.sh start
done
echo "Listo. Verifique el agente en Organization settings → Agent pools → $POOL."
echo "Cierre sesión y vuelva a entrar (o reinicie el servicio) para que el usuario quede en el grupo docker."

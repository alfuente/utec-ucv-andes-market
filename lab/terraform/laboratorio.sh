#!/usr/bin/env bash
# Prepara, aplica y administra el laboratorio con Terraform (bash: Linux, macOS, WSL o Azure Cloud Shell).
# Versión PowerShell equivalente: laboratorio.ps1
# (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026
#
# Uso (desde lab/terraform):
#   ./laboratorio.sh verificar        herramientas, sesión de Azure, terraform.tfvars y secretos
#   ./laboratorio.sh aplicar          terraform init + apply (crea o actualiza todo)
#   ./laboratorio.sh gates-on         sesión 5: críticos y altos rompen el pipeline de todas las parejas
#   ./laboratorio.sh gates-off        vuelve el quality gate a modo observación
#   ./laboratorio.sh salidas          URL de DefectDojo, clave de admin, SSH y comandos de encendido
#   ./laboratorio.sh destruir         borra todo al terminar el curso
#
# Secretos (si no están definidos, el script los pide sin mostrarlos en pantalla):
#   AZDO_ORG_SERVICE_URL        https://dev.azure.com/<organizacion>
#   AZDO_PERSONAL_ACCESS_TOKEN  PAT de Terraform (alcance completo, vigencia corta)
#   TF_VAR_agente_pat           PAT del agente (solo con crear_vm = true)
#   TF_VAR_defectdojo_token     API key v2 de DefectDojo (solo con crear_vm = false)
#   TF_VAR_repo_fuente_token    token de lectura del repositorio fuente (vacío si es público)
set -euo pipefail
cd "$(dirname "$0")"
ACCION="${1:-ayuda}"

pedir() {   # pedir VARIABLE "descripción" [secreto] [opcional]
  local nombre="$1" texto="$2" secreto="${3:-}" opcional="${4:-}" valor
  if [ -n "${!nombre:-}" ]; then return; fi
  if [ "$secreto" = "secreto" ]; then read -r -s -p "$texto: " valor; echo; else read -r -p "$texto: " valor; fi
  if [ -z "$valor" ] && [ "$opcional" != "opcional" ]; then echo "Falta $nombre." >&2; exit 1; fi
  export "$nombre=$valor"
}

verificar() {
  for h in terraform az; do
    command -v "$h" >/dev/null || { echo "Falta '$h' en el PATH (en Azure Cloud Shell ya vienen instalados)." >&2; exit 1; }
  done
  terraform version | head -1
  if ! az account show >/dev/null 2>&1; then echo "Inicie sesión en Azure:"; az login >/dev/null; fi
  export ARM_SUBSCRIPTION_ID="${ARM_SUBSCRIPTION_ID:-$(az account show --query id -o tsv)}"
  echo "Suscripción de Azure: $(az account show --query name -o tsv) ($ARM_SUBSCRIPTION_ID)"
  if [ ! -f terraform.tfvars ]; then
    cp terraform.tfvars.ejemplo terraform.tfvars
    echo "Se creó terraform.tfvars desde el ejemplo. Complételo (parejas, aprobador, ips_permitidas, ssh_clave_publica)"
    echo "y vuelva a ejecutar este comando."
    exit 1
  fi
  if grep -qE '<usuario-docente>|<su-|ejemplo\.com' terraform.tfvars; then
    echo "terraform.tfvars todavía tiene valores de ejemplo: revíselo antes de aplicar." >&2; exit 1
  fi
  pedir AZDO_ORG_SERVICE_URL "URL de la organización (https://dev.azure.com/<organizacion>)"
  pedir AZDO_PERSONAL_ACCESS_TOKEN "PAT de Terraform" secreto
  if grep -qE '^[[:space:]]*crear_vm[[:space:]]*=[[:space:]]*false' terraform.tfvars; then
    echo "Modo local (crear_vm = false): no se crea nada en Azure; DefectDojo y el agente corren en su equipo."
    pedir TF_VAR_defectdojo_token "API key v2 de su DefectDojo local" secreto
  else
    if grep -qE 'AAAA\.\.\.' terraform.tfvars; then echo "Falta ssh_clave_publica en terraform.tfvars." >&2; exit 1; fi
    pedir TF_VAR_agente_pat "PAT del agente (Agent Pools: Read & manage)" secreto
  fi
  pedir TF_VAR_repo_fuente_token "Token del repositorio fuente (Enter si es público)" secreto opcional
  echo "Verificación completa."
}

cambiar_gate() {   # cambiar_gate true|false
  if grep -qE '^[[:space:]]*gate_activo[[:space:]]*=' terraform.tfvars; then
    sed -i.bak -E "s/^([[:space:]]*gate_activo[[:space:]]*=[[:space:]]*)(true|false)/\1$1/" terraform.tfvars && rm -f terraform.tfvars.bak
  else
    echo "gate_activo = $1" >> terraform.tfvars
  fi
  echo "gate_activo = $1 en terraform.tfvars"
}

case "$ACCION" in
  verificar) verificar ;;
  aplicar)   verificar; terraform init -upgrade -input=false; terraform apply ;;
  gates-on)  verificar; cambiar_gate true;  terraform apply -target=azuredevops_variable_group.defectdojo ;;
  gates-off) verificar; cambiar_gate false; terraform apply -target=azuredevops_variable_group.defectdojo ;;
  salidas)
    terraform output
    echo; echo "Clave de admin de DefectDojo:"; terraform output -raw defectdojo_clave_admin 2>/dev/null || echo "(no aplica: crear_vm = false)"; echo ;;
  destruir)  verificar; terraform destroy ;;
  *) sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//' ;;
esac

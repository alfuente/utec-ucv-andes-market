# ------------------------------------------------------------------ Azure DevOps
variable "proyectos" {
  description = "Proyectos a crear. Uno para la demo del docente y uno por pareja; la clave es el nombre del proyecto."
  type = map(object({
    descripcion = string
    miembros    = list(string) # correos de los integrantes (se agregan como Contributors)
  }))
  default = {
    "andes-demo" = { descripcion = "Demo del docente", miembros = [] }
  }
}

variable "repo_fuente_url" {
  description = "URL Git desde donde se importa Andes Market (repositorio del docente en GitHub o Azure Repos)."
  type        = string
}

variable "repo_fuente_usuario" {
  description = "Usuario para importar si el repositorio fuente es privado (vacío si es público)."
  type        = string
  default     = ""
}

variable "repo_fuente_token" {
  description = "Token de solo lectura del repositorio fuente (vacío si es público)."
  type        = string
  default     = ""
  sensitive   = true
}

variable "aprobador" {
  description = "Correo del docente: aprueba los despliegues al environment andes-lab."
  type        = string
}

variable "pool_agentes" {
  description = "Pool de agentes propios (nivel organización). Debe coincidir con el parámetro pool de pipelines/seguridad.yml."
  type        = string
  default     = "Andes-Lab"
}

variable "licencia_participantes" {
  description = "basic (necesaria para Repos en proyectos privados; 5 gratis por organización) o stakeholder."
  type        = string
  default     = "basic"
}

variable "grupo_colaboradores" {
  description = "Nombre del grupo de colaboradores del proyecto (en organizaciones en español puede aparecer traducido)."
  type        = string
  default     = "Contributors"
}

variable "gate_activo" {
  description = "false: el quality gate solo advierte. true (desde la sesión 5): críticos y altos rompen el pipeline de todas las parejas."
  type        = bool
  default     = false
}

# ------------------------------------------------------------------ VM del laboratorio en Azure
variable "crear_vm" {
  description = "true: crea en Azure la VM con SonarQube y el agente ya instalados. false: usa una máquina propia (scripts de lab/)."
  type        = bool
  default     = true
}

variable "ubicacion" {
  description = "Región de Azure."
  type        = string
  default     = "eastus2"
}

variable "tamano_vm" {
  description = "Tamaño de la VM: 4 vCPU y 16 GB alcanzan para SonarQube, el agente y Andes Market completo."
  type        = string
  default     = "Standard_B4as_v2"
}

variable "ssh_clave_publica" {
  description = "Contenido de su clave SSH pública (ssh-keygen -t ed25519; luego cat ~/.ssh/id_ed25519.pub)."
  type        = string
  default     = ""
}

variable "ips_permitidas" {
  description = "IPs o rangos (CIDR) que pueden entrar por SSH y abrir SonarQube: la suya y la de la red del cliente."
  type        = list(string)
  default     = []
}

variable "agente_pat" {
  description = "PAT con alcance Agent Pools (Read & manage) para registrar el agente. Vigencia de 1 día: después de registrarse el agente no lo usa."
  type        = string
  default     = ""
  sensitive   = true
}

variable "apagado_diario" {
  description = "Hora de apagado automático de la VM (HHMM, hora de Lima). Se enciende con: az vm start."
  type        = string
  default     = "2300"
}

variable "agente_version" {
  description = "Versión del agente de Azure Pipelines (ver Organization settings → Agent pools → New agent)."
  type        = string
  default     = "4.274.1"
}

# ------------------------------------------------------------------ Si NO se crea la VM
variable "sonar_url" {
  description = "Solo con crear_vm = false: URL de SonarQube alcanzable desde los agentes (con el agente en Docker: http://host.docker.internal:9000)."
  type        = string
  default     = "http://host.docker.internal:9000"
}

# ------------------------------------------------------------------ SonarQube (con o sin VM)
variable "sonar_tokens" {
  description = "Token de análisis de SonarQube por proyecto (proyecto → token). Los genera lab/sonarqube/levantar-sonarqube; en la VM quedan en /opt/lab/sonarqube-tokens.txt."
  type        = map(string)
  default     = {}
  sensitive   = true
}

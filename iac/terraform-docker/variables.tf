variable "docker_host" {
  description = "Conexión al Docker del equipo"
  type        = string
  default     = "npipe:////./pipe/docker_engine"
}

variable "prefijo" {
  description = "Prefijo de los contenedores y de la red, para no chocar con docker compose ni con kind"
  type        = string
  default     = "tf"
}

variable "servicios" {
  description = "Servicios de Andes Market que se despliegan y el puerto del equipo donde se publican"
  type        = map(number)
  default = {
    identity      = 18091
    catalog       = 18092
    orders        = 18093
    payments      = 18094
    notifications = 18096
    gateway       = 18081
    web           = 18080
  }
}

variable "ip_publicacion" {
  description = "Interfaz del equipo donde se publican los puertos (0.0.0.0 = todas)"
  type        = string
  default     = "0.0.0.0"
}

# La clave de sa de SQL Server queda en el código y en el estado: es una de las fallas que se revisan en las sesiones 6 y 7.
variable "sa_clave" {
  description = "Clave del usuario sa de SQL Server (la misma de docker-compose.yml)"
  type        = string
  default     = "SqlServer#2026"
  sensitive   = true
}

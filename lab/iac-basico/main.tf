# Práctica mínima de Terraform · curso DevSecOps UCV 2026 · (c) Alejandro Fuentes de la Hoz
# Un servidor web (nginx) en el Docker Desktop de su computador, descrito como código. Sin costo de nube.

terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"   # el «proveedor»: el traductor entre Terraform y Docker
      version = "~> 3.6"
    }
  }
}

provider "docker" {
  host = "npipe:////./pipe/docker_engine"   # Docker Desktop en Windows
}

variable "puerto" {
  description = "Puerto de su computador donde se abre la página"
  type        = number
  default     = 8081
}

# Recurso 1: la imagen (equivale a «docker pull nginx:1.27-alpine»)
resource "docker_image" "nginx" {
  name         = "nginx:1.27-alpine"
  keep_locally = true            # al destruir, no borra la imagen de su equipo
}

# Recurso 2: el contenedor (equivale a «docker run -d --name curso-web -p 8081:80 nginx:1.27-alpine»)
resource "docker_container" "web" {
  name  = "curso-web"
  image = docker_image.nginx.image_id   # depende del recurso 1: Terraform lo crea primero
  ports {
    internal = 80
    external = var.puerto
  }
}

output "url" {
  value = "http://localhost:${var.puerto}"
}

# Andes Market con Terraform sobre el Docker de su equipo (sesión 5 · introducción a IaC). Sin costo de nube.
# (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026
terraform {
  required_version = ">= 1.6"
  required_providers {
    # Versión fijada: un cambio de proveedor se revisa por PR
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 3.6"
    }
  }
  # El estado vive en el equipo (archivo local). En el pipeline se guarda en un volumen de Docker
  # (ver pipeline.yml). En la nube iría en un backend remoto con bloqueo y cifrado (sesión 7).
  backend "local" {}
}

provider "docker" {
  # Windows con Docker Desktop, desde PowerShell: npipe:////./pipe/docker_engine (valor por defecto)
  # El pipeline corre en el agente Linux y usa unix:///var/run/docker.sock (ver pipeline.yml)
  host = var.docker_host
}

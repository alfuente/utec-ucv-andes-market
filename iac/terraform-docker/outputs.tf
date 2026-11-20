output "url_tienda" {
  description = "Andes Market desplegado por Terraform"
  value       = "http://localhost:${var.servicios["web"]}"
}

output "contenedores" {
  description = "Contenedores que administra Terraform"
  value       = concat([docker_container.sqlserver.name], [for c in docker_container.servicio : c.name])
}

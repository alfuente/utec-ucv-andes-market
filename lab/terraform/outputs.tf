output "proyectos" {
  description = "Proyectos creados (nombre → ID)"
  value       = { for k, p in azuredevops_project.p : k => p.id }
}

output "pipelines_seguridad" {
  description = "ID del pipeline andes-seguridad por proyecto"
  value       = { for k, d in azuredevops_build_definition.seguridad : k => d.id }
}

output "defectdojo_url" {
  description = "DefectDojo para los navegadores (certificado de la CA interna de Caddy: el navegador pedirá aceptarlo)"
  value       = var.crear_vm ? "https://${azurerm_public_ip.lab[0].ip_address}" : var.defectdojo_url
}

output "defectdojo_clave_admin" {
  description = "Clave inicial del usuario admin de DefectDojo: cámbiela en el primer ingreso"
  value       = var.crear_vm ? random_password.dd_admin[0].result : null
  sensitive   = true
}

output "ssh" {
  description = "Conexión SSH a la VM del laboratorio"
  value       = var.crear_vm ? "ssh azureuser@${azurerm_public_ip.lab[0].ip_address}" : null
}

output "encender_y_apagar" {
  description = "La VM se apaga sola cada día; enciéndala antes de clase"
  value       = var.crear_vm ? "az vm start -g rg-devsecops-lab -n vm-devsecops-lab   ·   az vm deallocate -g rg-devsecops-lab -n vm-devsecops-lab" : null
}

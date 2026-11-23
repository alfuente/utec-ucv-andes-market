output "proyectos" {
  description = "Proyectos creados (nombre → ID)"
  value       = { for k, p in azuredevops_project.p : k => p.id }
}

output "pipelines_seguridad" {
  description = "ID del pipeline andes-seguridad por proyecto"
  value       = { for k, d in azuredevops_build_definition.seguridad : k => d.id }
}

output "sonarqube_url" {
  description = "SonarQube para los navegadores (certificado de la CA interna de Caddy: el navegador pedirá aceptarlo)"
  value       = var.crear_vm ? "https://${azurerm_public_ip.lab[0].ip_address}" : var.sonar_url
}

output "sonarqube_tokens" {
  description = "Dónde están la clave de admin y los tokens por proyecto que generó la VM"
  value       = var.crear_vm ? "ssh azureuser@${azurerm_public_ip.lab[0].ip_address} sudo cat /opt/lab/sonarqube-tokens.txt" : "lab/sonarqube/levantar-sonarqube <proyecto> en su equipo"
}

output "ssh" {
  description = "Conexión SSH a la VM del laboratorio"
  value       = var.crear_vm ? "ssh azureuser@${azurerm_public_ip.lab[0].ip_address}" : null
}

output "encender_y_apagar" {
  description = "La VM se apaga sola cada día; enciéndala antes de clase"
  value       = var.crear_vm ? "az vm start -g rg-devsecops-lab -n vm-devsecops-lab   ·   az vm deallocate -g rg-devsecops-lab -n vm-devsecops-lab" : null
}

# Red propia: los servicios se encuentran por nombre (sqlserver, catalog, gateway...), igual que en docker compose.
resource "docker_network" "andes" {
  name = "${var.prefijo}-andes"
}

# ---------------------------------------------------------------- Base de datos
resource "docker_image" "sqlserver" {
  name         = "mcr.microsoft.com/mssql/server:2022-latest"
  keep_locally = true
}

resource "docker_container" "sqlserver" {
  name    = "${var.prefijo}-sqlserver"
  image   = docker_image.sqlserver.image_id
  restart = "unless-stopped"
  env     = ["ACCEPT_EULA=Y", "MSSQL_SA_PASSWORD=${var.sa_clave}"]

  networks_advanced {
    name    = docker_network.andes.name
    aliases = ["sqlserver"]
  }

  # Sin bloque «ports»: la base no se publica en el equipo; solo la ven los servicios de la red.
  healthcheck {
    test     = ["CMD-SHELL", "/opt/mssql-tools18/bin/sqlcmd -C -S localhost -U sa -P \"$MSSQL_SA_PASSWORD\" -Q 'SELECT 1' || exit 1"]
    interval = "10s"
    retries  = 12
  }
  # Terraform espera a que el healthcheck pase antes de seguir
  wait         = true
  wait_timeout = 300
}

# Carga inicial (db/init.sql): contenedor que corre una vez y termina, como db-init en docker compose.
resource "docker_container" "carga_inicial" {
  name     = "${var.prefijo}-carga-inicial"
  image    = docker_image.sqlserver.image_id
  must_run = false
  attach   = true
  logs     = true

  entrypoint = ["/opt/mssql-tools18/bin/sqlcmd", "-C", "-S", "sqlserver", "-U", "sa", "-P", var.sa_clave, "-i", "/init/init.sql"]

  upload {
    file    = "/init/init.sql"
    content = file("${path.module}/../../db/init.sql")
  }

  networks_advanced {
    name = docker_network.andes.name
  }

  depends_on = [docker_container.sqlserver]
}

# ---------------------------------------------------------------- Servicios
# Usa las imágenes que construye «docker compose -p andes build» (andes-web, andes-catalog, ...).
data "docker_image" "servicio" {
  for_each = var.servicios
  name     = "andes-${each.key}:latest"
}

resource "docker_container" "servicio" {
  for_each = var.servicios

  name    = "${var.prefijo}-${each.key}"
  image   = data.docker_image.servicio[each.key].id
  restart = "unless-stopped"

  networks_advanced {
    name    = docker_network.andes.name
    aliases = [each.key]
  }

  ports {
    internal = 8080
    external = each.value
    ip       = var.ip_publicacion
  }

  depends_on = [docker_container.carga_inicial]
}

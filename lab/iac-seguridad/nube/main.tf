# Nube de referencia de la «Tienda del curso» · curso DevSecOps UCV 2026 · (c) Alejandro Fuentes de la Hoz
# SOLO PARA ANÁLISIS: este archivo no se despliega. Tiene malas configuraciones a propósito, como las que deja
# alguien con apuro un viernes en la tarde. Checkov lo lee sin conectarse a Azure.

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.100"
    }
  }
}

provider "azurerm" {
  features {}
}

resource "azurerm_resource_group" "tienda" {
  name     = "rg-tienda-dev"
  location = "eastus2"
}

# 1 · Almacenamiento de documentos de clientes
resource "azurerm_storage_account" "documentos" {
  name                            = "tiendadocs2026"
  resource_group_name             = azurerm_resource_group.tienda.name
  location                        = azurerm_resource_group.tienda.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_0"     # TLS antiguo
  enable_https_traffic_only       = false        # acepta HTTP sin cifrar
  allow_nested_items_to_be_public = true         # permite contenedores públicos
}

resource "azurerm_storage_container" "boletas" {
  name                  = "boletas"
  storage_account_name  = azurerm_storage_account.documentos.name
  container_access_type = "blob"                 # cualquiera con la URL lee las boletas
}

# 2 · Red de la máquina de administración
resource "azurerm_network_security_group" "admin" {
  name                = "nsg-admin"
  location            = azurerm_resource_group.tienda.location
  resource_group_name = azurerm_resource_group.tienda.name

  security_rule {
    name                       = "ssh-desde-cualquier-lugar"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = "*"             # todo internet
    destination_address_prefix = "*"
  }
}

# 3 · Base de datos
resource "azurerm_mssql_server" "tienda" {
  name                          = "sql-tienda-dev"
  resource_group_name           = azurerm_resource_group.tienda.name
  location                      = azurerm_resource_group.tienda.location
  version                       = "12.0"
  administrator_login           = "sqladmin"
  administrator_login_password  = "Tienda-SQL-2026!"   # clave escrita en el código
  minimum_tls_version           = "1.0"
  public_network_access_enabled = true
}

resource "azurerm_mssql_firewall_rule" "todo_internet" {
  name             = "abrir-todo"
  server_id        = azurerm_mssql_server.tienda.id
  start_ip_address = "0.0.0.0"
  end_ip_address   = "255.255.255.255"
}

# 4 · Bóveda de secretos
resource "azurerm_key_vault" "tienda" {
  name                          = "kv-tienda-dev"
  location                      = azurerm_resource_group.tienda.location
  resource_group_name           = azurerm_resource_group.tienda.name
  tenant_id                     = "00000000-0000-0000-0000-000000000000"
  sku_name                      = "standard"
  purge_protection_enabled      = false
  public_network_access_enabled = true
}

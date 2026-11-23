# VM del laboratorio en Azure: Ubuntu 24.04 con Docker, DefectDojo (detrás de HTTPS) y el agente propio de
# Azure Pipelines, instalados por cloud-init en el primer arranque (unos 15 minutos).
# (c) Alejandro Fuentes de la Hoz · Curso DevSecOps UCV 2026

locals {
  vm = var.crear_vm ? 1 : 0
}

resource "random_password" "dd_admin" {
  count   = local.vm
  length  = 20
  special = false
}

resource "random_id" "dd_token" {
  count       = local.vm
  byte_length = 20 # 40 caracteres hexadecimales, el formato de los tokens de DefectDojo
}

resource "azurerm_resource_group" "lab" {
  count    = local.vm
  name     = "rg-devsecops-lab"
  location = var.ubicacion
  tags     = { curso = "devsecops-ucv-2026" }
}

resource "azurerm_virtual_network" "lab" {
  count               = local.vm
  name                = "vnet-lab"
  address_space       = ["10.50.0.0/16"]
  location            = azurerm_resource_group.lab[0].location
  resource_group_name = azurerm_resource_group.lab[0].name
}

resource "azurerm_subnet" "lab" {
  count                = local.vm
  name                 = "snet-lab"
  resource_group_name  = azurerm_resource_group.lab[0].name
  virtual_network_name = azurerm_virtual_network.lab[0].name
  address_prefixes     = ["10.50.1.0/24"]
}

resource "azurerm_network_security_group" "lab" {
  count               = local.vm
  name                = "nsg-lab"
  location            = azurerm_resource_group.lab[0].location
  resource_group_name = azurerm_resource_group.lab[0].name

  lifecycle {
    precondition {
      condition     = length(var.ips_permitidas) > 0
      error_message = "Defina ips_permitidas: DefectDojo y SSH nunca quedan abiertos a todo internet."
    }
  }

  security_rule {
    name                       = "ssh-desde-ips-permitidas"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefixes    = var.ips_permitidas
    destination_address_prefix = "*"
  }
  security_rule {
    name                       = "defectdojo-https-desde-ips-permitidas"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "443"
    source_address_prefixes    = var.ips_permitidas
    destination_address_prefix = "*"
  }
}

resource "azurerm_public_ip" "lab" {
  count               = local.vm
  name                = "pip-lab"
  location            = azurerm_resource_group.lab[0].location
  resource_group_name = azurerm_resource_group.lab[0].name
  allocation_method   = "Static"
  sku                 = "Standard"
}

resource "azurerm_network_interface" "lab" {
  count               = local.vm
  name                = "nic-lab"
  location            = azurerm_resource_group.lab[0].location
  resource_group_name = azurerm_resource_group.lab[0].name

  ip_configuration {
    name                          = "principal"
    subnet_id                     = azurerm_subnet.lab[0].id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.lab[0].id
  }
}

resource "azurerm_network_interface_security_group_association" "lab" {
  count                     = local.vm
  network_interface_id      = azurerm_network_interface.lab[0].id
  network_security_group_id = azurerm_network_security_group.lab[0].id
}

resource "azurerm_linux_virtual_machine" "lab" {
  count                 = local.vm
  name                  = "vm-devsecops-lab"
  location              = azurerm_resource_group.lab[0].location
  resource_group_name   = azurerm_resource_group.lab[0].name
  size                  = var.tamano_vm
  admin_username        = "azureuser"
  network_interface_ids = [azurerm_network_interface.lab[0].id]

  admin_ssh_key {
    username   = "azureuser"
    public_key = var.ssh_clave_publica
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = 128
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  # Contiene secretos de un solo uso (PAT de registro del agente, clave inicial de DefectDojo): use un PAT de
  # 1 día y cambie la clave de admin de DefectDojo después del primer ingreso.
  custom_data = base64encode(templatefile("${path.module}/vm-cloud-init.yaml.tftpl", {
    dd_version     = var.defectdojo_version
    dd_admin_clave = random_password.dd_admin[0].result
    dd_token       = random_id.dd_token[0].hex
    ip_publica     = azurerm_public_ip.lab[0].ip_address
    azp_url        = data.azuredevops_client_config.actual.organization_url
    azp_token      = var.agente_pat
    azp_pool       = var.pool_agentes
    agente_version = var.agente_version
  }))

  # El pool debe existir antes de que el agente intente registrarse
  depends_on = [azuredevops_agent_pool.lab]

  lifecycle {
    ignore_changes = [custom_data] # cloud-init corre solo en el primer arranque
    precondition {
      condition     = var.ssh_clave_publica != "" && var.agente_pat != ""
      error_message = "Defina ssh_clave_publica y agente_pat (TF_VAR_agente_pat) para crear la VM."
    }
  }
}

data "azuredevops_client_config" "actual" {}

# Apagado diario para no pagar horas ociosas (se enciende con: az vm start -g rg-devsecops-lab -n vm-devsecops-lab)
resource "azurerm_dev_test_global_vm_shutdown_schedule" "lab" {
  count                 = local.vm
  virtual_machine_id    = azurerm_linux_virtual_machine.lab[0].id
  location              = azurerm_resource_group.lab[0].location
  enabled               = true
  daily_recurrence_time = var.apagado_diario
  timezone              = "SA Pacific Standard Time"

  notification_settings {
    enabled = false
  }
}

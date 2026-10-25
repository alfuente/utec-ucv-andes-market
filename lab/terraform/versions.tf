terraform {
  required_version = ">= 1.6"
  required_providers {
    azuredevops = {
      source  = "microsoft/azuredevops"
      version = "~> 1.16"
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

# Credenciales por variables de entorno (no las escriba en archivos):
#   AZDO_ORG_SERVICE_URL       = https://dev.azure.com/<organizacion>
#   AZDO_PERSONAL_ACCESS_TOKEN = PAT de la organización (no global), vigencia corta
#   ARM_SUBSCRIPTION_ID        = suscripción de Azure donde se crea la VM (después de "az login")
provider "azuredevops" {}

provider "azurerm" {
  features {}
}

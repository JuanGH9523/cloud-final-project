# Bootstrap: se ejecuta UNA sola vez, en local, por el propietario de la suscripcion.
# Su estado se guarda en local (terraform.tfstate, ignorado por Git) porque la
# cuenta donde se guardara el estado remoto todavia no existe.

terraform {
  required_version = ">= 1.6.0"

  required_providers {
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

provider "azurerm" {
  features {}

  subscription_id = var.subscription_id

  # Las claves de la cuenta del estado estan desactivadas: el provider
  # accede al plano de datos con Microsoft Entra ID.
  storage_use_azuread = true
}

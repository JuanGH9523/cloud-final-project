# Azure Container Registry (Integrante 2).
# Fichero separado de main.tf/outputs.tf para no editar los ficheros del
# Integrante 1: Terraform carga todos los .tf de la carpeta.

module "registry" {
  source = "./modules/registry"

  prefix              = local.prefix
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  # Quien ejecuta Terraform es el pipeline (identidad OIDC): recibe AcrPush.
  # Mismo criterio que module.keyvault (terraform_principal_id).
  push_principal_id = data.azurerm_client_config.current.object_id

  # La VM descarga la imagen con su identidad gestionada.
  pull_principal_ids = {
    vm = module.compute.virtual_machine_principal_id
  }

  tags = local.tags
}

output "acr_id" {
  description = "Identificador de Azure Container Registry"
  value       = module.registry.acr_id
}

output "acr_name" {
  description = "Nombre de Azure Container Registry"
  value       = module.registry.acr_name
}

output "acr_login_server" {
  description = "Servidor de inicio de sesion de Azure Container Registry"
  value       = module.registry.acr_login_server
}

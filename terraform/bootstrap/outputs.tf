# Valores que hay que copiar a GitHub (Settings > Secrets and variables > Actions > Variables).

output "tfstate_resource_group_name" {
  description = "GitHub variable TFSTATE_RESOURCE_GROUP"
  value       = azurerm_resource_group.bootstrap.name
}

output "tfstate_storage_account_name" {
  description = "GitHub variable TFSTATE_STORAGE_ACCOUNT"
  value       = azurerm_storage_account.tfstate.name
}

output "tfstate_container_name" {
  description = "Contenedor del estado remoto (fijo en terraform/backend.tf)"
  value       = azurerm_storage_container.tfstate.name
}

output "github_client_id" {
  description = "GitHub variable AZURE_CLIENT_ID (identidad del pipeline)"
  value       = azurerm_user_assigned_identity.github.client_id
}

output "github_principal_id" {
  description = "Object ID de la identidad del pipeline (para revisar sus roles)"
  value       = azurerm_user_assigned_identity.github.principal_id
}

output "tenant_id" {
  description = "GitHub variable AZURE_TENANT_ID"
  value       = azurerm_user_assigned_identity.github.tenant_id
}

output "subscription_id" {
  description = "GitHub variable AZURE_SUBSCRIPTION_ID"
  value       = data.azurerm_subscription.current.subscription_id
}

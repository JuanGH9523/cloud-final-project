output "acr_id" {
  description = "Identificador ARM del registro"
  value       = azurerm_container_registry.acr.id
}

output "acr_name" {
  description = "Nombre del registro (az acr login --name)"
  value       = azurerm_container_registry.acr.name
}

output "acr_login_server" {
  description = "Servidor de inicio de sesion, p. ej. acrcetdevab12cd34.azurecr.io"
  value       = azurerm_container_registry.acr.login_server
}

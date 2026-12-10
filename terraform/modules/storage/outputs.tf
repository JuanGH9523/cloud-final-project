output "storage_account_id" {
  description = "Identificador de la cuenta de almacenamiento"
  value       = azurerm_storage_account.storage.id
}

output "storage_account_name" {
  description = "Nombre de la cuenta de almacenamiento"
  value       = azurerm_storage_account.storage.name
}

output "storage_account_url" {
  description = "URL del servicio Blob Storage"
  value       = azurerm_storage_account.storage.primary_blob_endpoint
}

output "storage_container_name" {
  description = "Nombre del contenedor de ejecuciones"
  value       = azurerm_storage_container.executions.name
}

output "executions_container_id" {
  description = "Identificador ARM del contenedor de ejecuciones"
  value       = azurerm_storage_container.executions.id
}
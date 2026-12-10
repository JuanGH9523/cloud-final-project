output "resource_group_name" {
  description = "Nombre del grupo de recursos"
  value       = azurerm_resource_group.rg.name
}

output "location" {
  description = "Region del despliegue"
  value       = azurerm_resource_group.rg.location
}

output "virtual_machine_public_ip" {
  description = "IP publica de la maquina virtual"
  value       = module.network.public_ip_address
}

output "subnet_id" {
  description = "Identificador de la subred"
  value       = module.network.subnet_id
}

output "storage_account_name" {
  description = "Nombre de la cuenta de almacenamiento"
  value       = module.storage.storage_account_name
}

output "storage_account_url" {
  description = "URL de Blob Storage"
  value       = module.storage.storage_account_url
}

output "storage_container_name" {
  description = "Contenedor utilizado por la aplicacion"
  value       = module.storage.storage_container_name
}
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

output "postgresql_server_name" {
  description = "Nombre del servidor PostgreSQL"
  value       = module.database.server_name
}

output "postgresql_fqdn" {
  description = "Direccion del servidor PostgreSQL"
  value       = module.database.postgresql_fqdn
}

output "postgresql_database_name" {
  description = "Nombre de la base de datos"
  value       = module.database.database_name
}

output "postgresql_admin_username" {
  description = "Usuario administrador de PostgreSQL"
  value       = module.database.admin_username
}

output "key_vault_name" {
  description = "Nombre de Azure Key Vault"
  value       = module.keyvault.key_vault_name
}

output "key_vault_uri" {
  description = "URI de Azure Key Vault"
  value       = module.keyvault.key_vault_uri
}

output "postgresql_secret_name" {
  description = "Nombre del secreto de PostgreSQL"
  value       = module.keyvault.postgresql_secret_name
}

output "virtual_machine_id" {
  description = "Identificador de la maquina virtual"
  value       = module.compute.virtual_machine_id
}

output "virtual_machine_name" {
  description = "Nombre de la maquina virtual"
  value       = module.compute.virtual_machine_name
}

output "virtual_machine_principal_id" {
  description = "Identidad gestionada de la maquina virtual"
  value       = module.compute.virtual_machine_principal_id
}

output "virtual_machine_private_ip" {
  description = "IP privada de la maquina virtual"
  value       = module.compute.private_ip_address
}

output "virtual_machine_admin_username" {
  description = "Usuario administrador de la maquina virtual"
  value       = var.admin_username
}
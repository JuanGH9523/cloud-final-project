output "key_vault_id" {
  description = "Identificador de Key Vault"
  value       = azurerm_key_vault.vault.id
}

output "key_vault_name" {
  description = "Nombre de Key Vault"
  value       = azurerm_key_vault.vault.name
}

output "key_vault_uri" {
  description = "URI de Key Vault"
  value       = azurerm_key_vault.vault.vault_uri
}

output "postgresql_secret_name" {
  description = "Nombre del secreto de PostgreSQL"
  value       = azurerm_key_vault_secret.postgresql.name
}
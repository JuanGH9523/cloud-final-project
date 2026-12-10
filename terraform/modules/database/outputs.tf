output "server_id" {
  description = "Identificador del servidor PostgreSQL"
  value       = azurerm_postgresql_flexible_server.postgresql.id
}

output "server_name" {
  description = "Nombre del servidor PostgreSQL"
  value       = azurerm_postgresql_flexible_server.postgresql.name
}

output "postgresql_fqdn" {
  description = "Direccion del servidor PostgreSQL"
  value       = azurerm_postgresql_flexible_server.postgresql.fqdn
}

output "database_name" {
  description = "Nombre de la base de datos"
  value       = azurerm_postgresql_flexible_server_database.database.name
}

output "admin_username" {
  description = "Usuario administrador de PostgreSQL"
  value       = var.admin_username
}

output "admin_password" {
  description = "Contrasena generada para PostgreSQL"
  value       = random_password.postgresql.result
  sensitive   = true
}
resource "random_string" "suffix" {
  length  = 8
  special = false
  upper   = false
  lower   = true
  numeric = true
}

resource "random_password" "postgresql" {
  length           = 32
  special          = true
  override_special = "!#%_-"
  min_lower        = 4
  min_upper        = 4
  min_numeric      = 4
  min_special      = 4
}

resource "azurerm_postgresql_flexible_server" "postgresql" {
  name                = "psql-${var.prefix}-${random_string.suffix.result}"
  resource_group_name = var.resource_group_name
  location            = var.location

  version                = "16"
  administrator_login    = var.admin_username
  administrator_password = random_password.postgresql.result

  sku_name   = var.sku_name
  storage_mb = var.storage_mb

  backup_retention_days         = 7
  geo_redundant_backup_enabled  = false
  public_network_access_enabled = true

  tags = var.tags

  lifecycle {
    # Azure asigna una zona de disponibilidad al crear el servidor si no se
    # indica ninguna. Sin esto, el siguiente plan intenta quitarla (zone -> null)
    # y el apply falla: la zona solo se puede cambiar con alta disponibilidad.
    ignore_changes = [zone]
  }
}

resource "azurerm_postgresql_flexible_server_database" "database" {
  name      = var.database_name
  server_id = azurerm_postgresql_flexible_server.postgresql.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

resource "azurerm_postgresql_flexible_server_firewall_rule" "group" {
  count = nonsensitive(length(var.allowed_ips))

  name      = "allow-group-${count.index + 1}"
  server_id = azurerm_postgresql_flexible_server.postgresql.id

  start_ip_address = var.allowed_ips[count.index]
  end_ip_address   = var.allowed_ips[count.index]
}

resource "azurerm_postgresql_flexible_server_firewall_rule" "vm" {
  name      = "allow-virtual-machine"
  server_id = azurerm_postgresql_flexible_server.postgresql.id

  start_ip_address = var.vm_public_ip
  end_ip_address   = var.vm_public_ip
}

resource "azurerm_postgresql_flexible_server_configuration" "ssl" {
  name      = "require_secure_transport"
  server_id = azurerm_postgresql_flexible_server.postgresql.id
  value     = "ON"
}
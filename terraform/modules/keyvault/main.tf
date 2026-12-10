resource "random_string" "suffix" {
  length  = 8
  special = false
  upper   = false
  lower   = true
  numeric = true
}

resource "azurerm_key_vault" "vault" {
  name                = "kv-${var.prefix}-${random_string.suffix.result}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tenant_id           = var.tenant_id

  sku_name                   = "standard"
  rbac_authorization_enabled = true

  soft_delete_retention_days    = 7
  purge_protection_enabled      = false
  public_network_access_enabled = true

  tags = var.tags
}

resource "azurerm_role_assignment" "terraform_secrets" {
  scope                = azurerm_key_vault.vault.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = var.terraform_principal_id
}

resource "time_sleep" "wait_for_rbac" {
  depends_on = [
    azurerm_role_assignment.terraform_secrets
  ]

  create_duration = "120s"
}

resource "azurerm_key_vault_secret" "postgresql" {
  name         = "postgresql-password"
  value        = var.postgresql_password
  key_vault_id = azurerm_key_vault.vault.id

  depends_on = [
    time_sleep.wait_for_rbac
  ]

  tags = var.tags
}
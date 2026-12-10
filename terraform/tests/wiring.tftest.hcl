# Prueba de integracion SIN Azure: providers simulados (mock_provider).
# Comprueba que los modulos se conectan bien (registry <-> compute/keyvault) y
# que el nombre del ACR cumple el formato. No crea recursos reales.
# Ejecutar: terraform init -backend=false && terraform test

mock_provider "azurerm" {
  mock_resource "azurerm_resource_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-cet-dev" }
  }
  mock_resource "azurerm_storage_account" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-cet-dev/providers/Microsoft.Storage/storageAccounts/stcloudx" }
  }
  mock_resource "azurerm_virtual_network" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-cet-dev/providers/Microsoft.Network/virtualNetworks/vnet" }
  }
  mock_resource "azurerm_subnet" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-cet-dev/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-app" }
  }
  mock_resource "azurerm_network_security_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-cet-dev/providers/Microsoft.Network/networkSecurityGroups/nsg" }
  }
  mock_resource "azurerm_network_interface" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-cet-dev/providers/Microsoft.Network/networkInterfaces/nic" }
  }
  mock_resource "azurerm_postgresql_flexible_server" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-cet-dev/providers/Microsoft.DBforPostgreSQL/flexibleServers/psql" }
  }
  mock_data "azurerm_client_config" {
    defaults = { object_id = "11111111-1111-1111-1111-111111111111", tenant_id = "22222222-2222-2222-2222-222222222222" }
  }
  mock_resource "azurerm_storage_container" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Storage/storageAccounts/st/blobServices/default/containers/executions" }
  }
  mock_resource "azurerm_key_vault" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv" }
  }
  mock_resource "azurerm_container_registry" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.ContainerRegistry/registries/acr", login_server = "acrcetdevxxxx.azurecr.io" }
  }
  mock_resource "azurerm_public_ip" {
    defaults = { ip_address = "20.0.0.10", id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-cet-dev/providers/Microsoft.Network/publicIPAddresses/pip" }
  }
}
variables {
  subscription_id = "00000000-0000-0000-0000-000000000000"
  allowed_ips     = ["203.0.113.10"]
  ssh_public_key  = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQDhAxIV5HbiBa03qP399Tf+1NHNaGkXL2LH9W23LfhHzykD0ofPSJXQr7NVOenQSkJoypA8IrBpoqGQGs1662mXGFyhG8g+iplBjTHPLdW3PYg9GZ3JwjudDoUqemIAyd8/I10qGdUK3y3M+eyzZSm9I8Lrie/9NnhZGckkXbzAySgqi5r39tvDpVKIqL5zWcAY4rETLMc0ESOX1dmS1eqFnAYZ0Y3b/gL7NUzZPKlZSCDGOTikKZVoiiywP1whOCxsmh4268DiL0QtCF+MmKVdbZBsMELFCh3oj/GstaNlwctCAxdBNjFWLqeqnt5LnTrWDpFt5xSRU1cM6vEedJvh test"
  budget_email    = "test@example.com"
}
override_resource {
  target = module.keyvault.time_sleep.wait_for_rbac
}
run "plan" {
  command = apply
  assert {
    condition     = can(regex("^acrcetdev[a-z0-9]{8}$", module.registry.acr_name))
    error_message = "nombre ACR inesperado: ${module.registry.acr_name}"
  }
  assert {
    condition     = output.acr_login_server == "acrcetdevxxxx.azurecr.io"
    error_message = "login server"
  }
}

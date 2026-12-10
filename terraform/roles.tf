resource "azurerm_role_assignment" "vm_storage" {
  scope                = module.storage.executions_container_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = module.compute.virtual_machine_principal_id
  principal_type       = "ServicePrincipal"

  skip_service_principal_aad_check = true
}

resource "azurerm_role_assignment" "vm_keyvault" {
  scope                = module.keyvault.key_vault_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = module.compute.virtual_machine_principal_id
  principal_type       = "ServicePrincipal"

  skip_service_principal_aad_check = true
}
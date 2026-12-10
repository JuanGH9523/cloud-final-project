resource "random_string" "suffix" {
  length  = 8
  special = false
  upper   = false
  lower   = true
  numeric = true
}

resource "azurerm_container_registry" "acr" {
  # Solo letras y numeros (5-50). Ej.: acrcetdevab12cd34
  name                = "acr${replace(var.prefix, "-", "")}${random_string.suffix.result}"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = var.sku

  # Sin usuario administrador: solo identidades de Microsoft Entra ID con roles.
  admin_enabled = false

  # Modo de permisos clasico: los roles AcrPull/AcrPush se aplican a todo el registro.
  role_assignment_mode = "LegacyRegistryPermissions"

  # Basic no admite reglas de red ni private endpoints; el acceso queda protegido
  # por autenticacion obligatoria (pull anonimo desactivado).
  anonymous_pull_enabled        = false
  public_network_access_enabled = true

  tags = var.tags
}

resource "azurerm_role_assignment" "push" {
  scope                = azurerm_container_registry.acr.id
  role_definition_name = "AcrPush"
  principal_id         = var.push_principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "pull" {
  for_each = var.pull_principal_ids

  scope                = azurerm_container_registry.acr.id
  role_definition_name = "AcrPull"
  principal_id         = each.value
  principal_type       = "ServicePrincipal"

  # La identidad de la VM acaba de crearse: evita fallos por replicacion en Entra ID.
  skip_service_principal_aad_check = true
}

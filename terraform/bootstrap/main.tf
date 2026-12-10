data "azurerm_subscription" "current" {}

locals {
  tags = {
    project    = var.project_name
    component  = "bootstrap"
    university = "UAX"
    subject    = "Infraestructuras y Servicios en la Nube"
    managed_by = "Terraform"
  }

  # Unicos roles que el pipeline puede asignar o retirar (ver azurerm_role_assignment.pipeline_rbac_admin).
  delegable_roles = [
    "AcrPull",
    "AcrPush",
    "Storage Blob Data Contributor",
    "Key Vault Secrets User",
    "Key Vault Secrets Officer",
  ]

  delegable_role_guids = join(", ", [
    for role in data.azurerm_role_definition.delegable : role.role_definition_id
  ])
}

# ---------------------------------------------------------------------------
# Grupo de recursos independiente: NO lo gestiona la infraestructura principal,
# por lo que "terraform destroy" en terraform/ nunca lo toca.
# ---------------------------------------------------------------------------
resource "azurerm_resource_group" "bootstrap" {
  name     = "rg-${var.project_name}-tfstate"
  location = var.location
  tags     = local.tags
}

resource "azurerm_management_lock" "bootstrap" {
  name       = "lock-${var.project_name}-tfstate"
  scope      = azurerm_resource_group.bootstrap.id
  lock_level = "CanNotDelete"
  notes      = "Contiene el estado remoto de Terraform y la identidad del pipeline. No borrar."
}

# ---------------------------------------------------------------------------
# Cuenta de almacenamiento del estado remoto
# ---------------------------------------------------------------------------
resource "random_string" "suffix" {
  length  = 6
  special = false
  upper   = false
  lower   = true
  numeric = true
}

resource "azurerm_storage_account" "tfstate" {
  name                = "st${var.project_name}tfstate${random_string.suffix.result}"
  resource_group_name = azurerm_resource_group.bootstrap.name
  location            = azurerm_resource_group.bootstrap.location

  account_tier             = "Standard"
  account_replication_type = "LRS"
  account_kind             = "StorageV2"
  access_tier              = "Hot"

  https_traffic_only_enabled      = true
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  shared_access_key_enabled       = false
  default_to_oauth_authentication = true
  public_network_access_enabled   = true

  blob_properties {
    # Cada escritura del estado genera una version: se puede volver a una anterior.
    versioning_enabled = true

    delete_retention_policy {
      days = var.state_retention_days
    }

    container_delete_retention_policy {
      days = var.state_retention_days
    }
  }

  tags = local.tags

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_storage_container" "tfstate" {
  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.tfstate.id
  container_access_type = "private"

  lifecycle {
    prevent_destroy = true
  }
}

# ---------------------------------------------------------------------------
# Identidad del pipeline (GitHub Actions) con credenciales federadas OIDC.
# No existe ningun secreto: Azure confia en los tokens que emite GitHub
# solo para este repositorio y estos contextos.
# ---------------------------------------------------------------------------
resource "azurerm_user_assigned_identity" "github" {
  name                = "id-${var.project_name}-github"
  resource_group_name = azurerm_resource_group.bootstrap.name
  location            = azurerm_resource_group.bootstrap.location
  tags                = local.tags
}

resource "azurerm_federated_identity_credential" "pull_request" {
  name                      = "github-pull-request"
  resource_group_name       = azurerm_resource_group.bootstrap.name
  user_assigned_identity_id = azurerm_user_assigned_identity.github.id
  issuer                    = "https://token.actions.githubusercontent.com"
  audience                  = ["api://AzureADTokenExchange"]
  subject                   = "repo:${var.github_repository}:pull_request"
}

resource "azurerm_federated_identity_credential" "environment" {
  for_each = toset(var.github_environments)

  name                      = "github-environment-${each.value}"
  resource_group_name       = azurerm_resource_group.bootstrap.name
  user_assigned_identity_id = azurerm_user_assigned_identity.github.id
  issuer                    = "https://token.actions.githubusercontent.com"
  audience                  = ["api://AzureADTokenExchange"]
  subject                   = "repo:${var.github_repository}:environment:${each.value}"

  # Azure no admite crear credenciales federadas en paralelo sobre la misma identidad.
  depends_on = [azurerm_federated_identity_credential.pull_request]
}

# ---------------------------------------------------------------------------
# Permisos del pipeline
# ---------------------------------------------------------------------------

# 1) Crear, modificar y borrar recursos (incluido el grupo rg-cet-dev, la alerta
#    de presupuesto y Run Command). Contributor NO permite asignar roles ni borrar locks.
resource "azurerm_role_assignment" "pipeline_contributor" {
  scope                = data.azurerm_subscription.current.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.github.principal_id
  principal_type       = "ServicePrincipal"
  description          = "GitHub Actions: despliegue de la infraestructura principal"
}

# 2) Asignar roles, LIMITADO por una condicion ABAC a los roles de local.delegable_roles.
#    Con esto no puede darse Owner a si mismo ni a nadie.
data "azurerm_role_definition" "delegable" {
  for_each = toset(local.delegable_roles)
  name     = each.value
  scope    = data.azurerm_subscription.current.id
}

resource "azurerm_role_assignment" "pipeline_rbac_admin" {
  scope                = data.azurerm_subscription.current.id
  role_definition_name = "Role Based Access Control Administrator"
  principal_id         = azurerm_user_assigned_identity.github.principal_id
  principal_type       = "ServicePrincipal"
  description          = "GitHub Actions: solo puede asignar AcrPull, AcrPush, Storage Blob Data Contributor y Key Vault Secrets User/Officer"

  condition_version = "2.0"
  condition         = <<-EOT
    (
     (
      !(ActionMatches{'Microsoft.Authorization/roleAssignments/write'})
     )
     OR
     (
      @Request[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${local.delegable_role_guids}}
     )
    )
    AND
    (
     (
      !(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'})
     )
     OR
     (
      @Resource[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${local.delegable_role_guids}}
     )
    )
  EOT
}

# 3) Leer, escribir y bloquear (lease) el estado, solo en el contenedor tfstate.
resource "azurerm_role_assignment" "pipeline_state" {
  scope                = azurerm_storage_container.tfstate.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.github.principal_id
  principal_type       = "ServicePrincipal"
  description          = "GitHub Actions: lectura y escritura del estado remoto"
}

# El propietario que ejecuta el bootstrap tambien necesita acceso de datos al
# contenedor (Owner no incluye permisos de datos de Blob).
data "azurerm_client_config" "current" {}

resource "azurerm_role_assignment" "owner_state" {
  scope                = azurerm_storage_container.tfstate.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.current.object_id
  description          = "Propietario de la suscripcion: administracion del estado remoto"
}

# Resto del grupo: solo lectura del estado (terraform plan -lock=false en local).
resource "azurerm_role_assignment" "readers_state" {
  for_each = toset(var.state_reader_principal_ids)

  scope                = azurerm_storage_container.tfstate.id
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = each.value
  description          = "Miembro del grupo: lectura del estado remoto"
}

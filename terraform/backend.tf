# Estado remoto en la cuenta creada por terraform/bootstrap.
#
# Configuracion parcial: el grupo de recursos y el nombre de la cuenta (que lleva
# un sufijo aleatorio) se pasan en "terraform init":
#   - GitHub Actions: -backend-config con las variables TFSTATE_RESOURCE_GROUP y
#     TFSTATE_STORAGE_ACCOUNT.
#   - En local: terraform init -backend-config=backend.hcl (ver backend.hcl.example).
#
# use_azuread_auth = true -> acceso con Microsoft Entra ID (OIDC en el pipeline,
# "az login" en local). La cuenta tiene las claves de acceso desactivadas.
# El bloqueo del estado es automatico (lease del blob) durante plan/apply.

terraform {
  backend "azurerm" {
    container_name   = "tfstate"
    key              = "cet-dev.tfstate"
    use_azuread_auth = true
  }
}

locals {
  prefix = "${var.project_name}-${var.environment}"

  tags = {
    project     = var.project_name
    environment = var.environment
    university  = "UAX"
    subject     = "Infraestructuras y Servicios en la Nube"
    managed_by  = "Terraform"
  }
}

resource "azurerm_resource_group" "rg" {
  name     = "rg-${local.prefix}"
  location = var.location
  tags     = local.tags
}

module "network" {
  source = "./modules/network"

  prefix              = local.prefix
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  allowed_ips         = var.allowed_ips
  tags                = local.tags
}

module "storage" {
  source = "./modules/storage"

  prefix              = local.prefix
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = local.tags
}

module "database" {
  source = "./modules/database"

  prefix              = local.prefix
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  allowed_ips    = var.allowed_ips
  vm_public_ip   = module.network.public_ip_address
  admin_username = var.postgresql_admin_username
  database_name  = var.postgresql_database_name

  sku_name   = var.postgresql_sku_name
  storage_mb = var.postgresql_storage_mb

  tags = local.tags
}

data "azurerm_client_config" "current" {}

module "keyvault" {
  source = "./modules/keyvault"

  prefix              = local.prefix
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  tenant_id              = data.azurerm_client_config.current.tenant_id
  terraform_principal_id = data.azurerm_client_config.current.object_id
  postgresql_password    = module.database.admin_password

  tags = local.tags
}

module "compute" {
  source = "./modules/compute"

  prefix              = local.prefix
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  subnet_id    = module.network.subnet_id
  public_ip_id = module.network.public_ip_id

  vm_size                    = var.vm_size
  admin_username             = var.admin_username
  ssh_public_key             = var.ssh_public_key
  additional_ssh_public_keys = var.additional_ssh_public_keys

  cloud_init = file("${path.module}/../scripts/cloud-init.yaml.tftpl")

  tags = local.tags
}
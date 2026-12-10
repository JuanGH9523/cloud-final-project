output "resource_group_name" {
  description = "Nombre del grupo de recursos"
  value       = azurerm_resource_group.rg.name
}

output "location" {
  description = "Region del despliegue"
  value       = azurerm_resource_group.rg.location
}

output "virtual_machine_public_ip" {
  description = "IP publica de la maquina virtual"
  value       = module.network.public_ip_address
}

output "subnet_id" {
  description = "Identificador de la subred"
  value       = module.network.subnet_id
}
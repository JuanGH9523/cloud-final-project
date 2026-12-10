output "vnet_id" {
  description = "Identificador de la red virtual"
  value       = azurerm_virtual_network.vnet.id
}

output "subnet_id" {
  description = "Identificador de la subred"
  value       = azurerm_subnet.app.id

  depends_on = [
    azurerm_subnet_network_security_group_association.app
  ]
}

output "nsg_id" {
  description = "Identificador del grupo de seguridad"
  value       = azurerm_network_security_group.nsg.id
}

output "public_ip_id" {
  description = "Identificador de la IP publica"
  value       = azurerm_public_ip.vm.id
}

output "public_ip_address" {
  description = "Direccion IP publica de la VM"
  value       = azurerm_public_ip.vm.ip_address
}
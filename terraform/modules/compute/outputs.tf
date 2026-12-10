output "virtual_machine_id" {
  description = "Identificador de la maquina virtual"
  value       = azurerm_linux_virtual_machine.vm.id
}

output "virtual_machine_name" {
  description = "Nombre de la maquina virtual"
  value       = azurerm_linux_virtual_machine.vm.name
}

output "virtual_machine_principal_id" {
  description = "Identificador de la identidad gestionada"
  value       = azurerm_linux_virtual_machine.vm.identity[0].principal_id
}

output "network_interface_id" {
  description = "Identificador de la interfaz de red"
  value       = azurerm_network_interface.nic.id
}

output "private_ip_address" {
  description = "Direccion IP privada de la maquina virtual"
  value       = azurerm_network_interface.nic.private_ip_address
}
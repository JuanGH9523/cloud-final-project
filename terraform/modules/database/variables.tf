variable "prefix" {
  description = "Prefijo de los recursos"
  type        = string
}

variable "location" {
  description = "Region de Azure"
  type        = string
}

variable "resource_group_name" {
  description = "Grupo de recursos"
  type        = string
}

variable "allowed_ips" {
  description = "Direcciones IP publicas del grupo"
  type        = list(string)
  sensitive   = true
}

variable "vm_public_ip" {
  description = "Direccion IP publica de la maquina virtual"
  type        = string
}

variable "admin_username" {
  description = "Usuario administrador de PostgreSQL"
  type        = string
}

variable "database_name" {
  description = "Nombre de la base de datos"
  type        = string
}

variable "sku_name" {
  description = "Tamano del servidor PostgreSQL"
  type        = string
}

variable "storage_mb" {
  description = "Capacidad de almacenamiento en MB"
  type        = number
}

variable "tags" {
  description = "Etiquetas de los recursos"
  type        = map(string)
}
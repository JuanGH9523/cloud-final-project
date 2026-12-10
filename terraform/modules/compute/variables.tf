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

variable "subnet_id" {
  description = "Identificador de la subred"
  type        = string
}

variable "public_ip_id" {
  description = "Identificador de la IP publica"
  type        = string
}

variable "vm_size" {
  description = "Tamano de la maquina virtual"
  type        = string
}

variable "admin_username" {
  description = "Usuario administrador"
  type        = string
}

variable "ssh_public_key" {
  description = "Clave publica SSH"
  type        = string
}

variable "cloud_init" {
  description = "Configuracion inicial de la maquina virtual"
  type        = string
}

variable "tags" {
  description = "Etiquetas de los recursos"
  type        = map(string)
}

variable "additional_ssh_public_keys" {
  description = "Claves publicas SSH adicionales"
  type        = list(string)
  default     = []
}
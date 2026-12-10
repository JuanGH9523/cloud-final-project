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
  description = "Direcciones IP autorizadas para SSH"
  type        = list(string)
  sensitive   = true
}

variable "tags" {
  description = "Etiquetas de los recursos"
  type        = map(string)
}
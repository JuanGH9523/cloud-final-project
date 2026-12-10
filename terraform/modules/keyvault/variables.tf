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

variable "tenant_id" {
  description = "Identificador del tenant de Azure"
  type        = string
}

variable "terraform_principal_id" {
  description = "Identidad que ejecuta Terraform"
  type        = string
}

variable "postgresql_password" {
  description = "Contrasena de PostgreSQL"
  type        = string
  sensitive   = true
}

variable "tags" {
  description = "Etiquetas de los recursos"
  type        = map(string)
}
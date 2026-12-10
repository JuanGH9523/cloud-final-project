variable "prefix" {
  description = "Prefijo de los recursos (local.prefix de la raiz, p. ej. cet-dev)"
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

variable "sku" {
  description = "SKU del registro. Basic es el mas economico y suficiente para el proyecto"
  type        = string
  default     = "Basic"

  validation {
    condition     = contains(["Basic", "Standard", "Premium"], var.sku)
    error_message = "El SKU debe ser Basic, Standard o Premium."
  }
}

variable "push_principal_id" {
  description = "Object ID de la identidad que publica imagenes (pipeline de GitHub Actions)"
  type        = string
}

variable "pull_principal_ids" {
  description = "Identidades que descargan imagenes (clave fija => object ID), p. ej. { vm = ... }"
  type        = map(string)
  default     = {}
}

variable "tags" {
  description = "Etiquetas de los recursos"
  type        = map(string)
}

variable "subscription_id" {
  description = "Identificador de la suscripcion de Azure"
  type        = string
}

variable "project_name" {
  description = "Nombre del proyecto"
  type        = string
  default     = "cet"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,7}$", var.project_name))
    error_message = "El nombre debe tener entre 2 y 8 caracteres alfanumericos en minusculas y comenzar por una letra."
  }
}

variable "location" {
  description = "Region de Azure"
  type        = string
  default     = "denmarkeast"
}

variable "environment" {
  description = "Entorno del proyecto"
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "El entorno debe ser dev, test o prod."
  }
}

variable "allowed_ips" {
  description = "Direcciones IPv4 publicas autorizadas"
  type        = list(string)
  sensitive   = true

  validation {
    condition = length(var.allowed_ips) > 0 && alltrue([
      for ip in var.allowed_ips :
      can(cidrnetmask("${ip}/32")) &&
      ip != "0.0.0.0"
    ])

    error_message = "Introduce direcciones IPv4 individuales y no utilices 0.0.0.0."
  }
}

variable "vm_size" {
  description = "Tamano de la maquina virtual"
  type        = string
  default     = "Standard_B1ms"
}

variable "admin_username" {
  description = "Usuario administrador de la maquina virtual"
  type        = string
  default     = "azureuser"
}

variable "ssh_public_key" {
  description = "Clave publica SSH para acceder a la VM"
  type        = string
}

variable "postgresql_admin_username" {
  description = "Usuario administrador de PostgreSQL"
  type        = string
  default     = "cloudadmin"
}

variable "postgresql_database_name" {
  description = "Nombre de la base de datos"
  type        = string
  default     = "cloud_project"
}

variable "budget_amount" {
  description = "Presupuesto mensual para la alerta"
  type        = number
  default     = 20
}

variable "budget_email" {
  description = "Correo que recibira las alertas de presupuesto"
  type        = string
  sensitive   = true
}

variable "postgresql_sku_name" {
  description = "Tamano del servidor PostgreSQL"
  type        = string
  default     = "B_Standard_B1ms"
}

variable "postgresql_storage_mb" {
  description = "Almacenamiento de PostgreSQL en MB"
  type        = number
  default     = 32768
}

variable "budget_start_date" {
  description = "Fecha de inicio del presupuesto mensual"
  type        = string
  default     = "2026-12-01T00:00:00Z"
}

variable "additional_ssh_public_keys" {
  description = "Claves publicas SSH adicionales del grupo"
  type        = list(string)
  default     = []
}
variable "subscription_id" {
  description = "Identificador de la suscripcion de Azure"
  type        = string
}

variable "project_name" {
  description = "Nombre del proyecto"
  type        = string
  default     = "cet"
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
}

variable "allowed_ips" {
  description = "Direcciones IPv4 publicas autorizadas"
  type        = list(string)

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
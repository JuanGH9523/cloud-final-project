variable "subscription_id" {
  description = "Identificador de la suscripcion de Azure"
  type        = string
}

variable "project_name" {
  description = "Prefijo del proyecto (el mismo que en la infraestructura principal)"
  type        = string
  default     = "cet"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,7}$", var.project_name))
    error_message = "Entre 2 y 8 caracteres alfanumericos en minusculas, empezando por letra."
  }
}

variable "location" {
  description = "Region de Azure (permitida por la politica de Azure for Students)"
  type        = string
  default     = "denmarkeast"
}

variable "github_repository" {
  description = "Repositorio de GitHub en formato propietario/nombre, con las mayusculas exactas"
  type        = string
  default     = "JuanGH9523/cloud-final-project"

  validation {
    condition     = can(regex("^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$", var.github_repository))
    error_message = "Formato esperado: propietario/repositorio."
  }
}

variable "github_environments" {
  description = "Environments de GitHub que podran autenticarse en Azure (deploy y destroy)"
  type        = list(string)
  default     = ["production", "destroy"]
}

variable "state_reader_principal_ids" {
  description = "Object IDs de los miembros del grupo que pueden LEER el estado (terraform plan en local)"
  type        = list(string)
  default     = []
}

variable "state_retention_days" {
  description = "Dias que se conservan versiones y blobs borrados del estado"
  type        = number
  default     = 30
}

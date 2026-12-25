variable "bucket_name" {
  description = "Nombre del bucket del data lake"
  type        = string
}

variable "force_destroy" {
  description = "Permite borrar el bucket aunque tenga archivos (solo para desarrollo)"
  type        = bool
  default     = false
}
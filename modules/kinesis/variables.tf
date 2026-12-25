variable "name_prefix" {
  description = "Prefijo de los nombres, por ejemplo pulso-dev"
  type        = string
}

variable "shard_count" {
  description = "Cantidad de shards del stream (1 MB/s de entrada por shard)"
  type        = number

  validation {
    condition     = var.shard_count >= 2
    error_message = "Se necesitan al menos 2 shards."
  }
}

variable "data_bucket_arn" {
  description = "ARN del bucket donde Firehose guarda los datos"
  type        = string
}

variable "buffer_size_mb" {
  description = "Firehose entrega al juntar esta cantidad de MB"
  type        = number
  default     = 5
}

variable "buffer_interval_seconds" {
  description = "Firehose entrega al pasar esta cantidad de segundos"
  type        = number
  default     = 60
}
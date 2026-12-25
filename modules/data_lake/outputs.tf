output "bucket_name" {
  description = "Nombre del bucket del data lake"
  value       = aws_s3_bucket.this.bucket
}

output "bucket_arn" {
  description = "ARN del bucket del data lake"
  value       = aws_s3_bucket.this.arn
}
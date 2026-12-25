output "stream_name" {
  description = "Nombre del Kinesis Data Stream"
  value       = aws_kinesis_stream.this.name
}

output "stream_arn" {
  description = "ARN del Kinesis Data Stream"
  value       = aws_kinesis_stream.this.arn
}

output "firehose_name" {
  description = "Nombre del delivery stream de Firehose"
  value       = aws_kinesis_firehose_delivery_stream.this.name
}

output "alarm_names" {
  description = "Nombres de las alarmas de CloudWatch"
  value       = [for a in aws_cloudwatch_metric_alarm.throughput : a.alarm_name]
}
locals {
  name_prefix = "pulso-${var.environment}"
}

module "data_lake" {
  source = "../../modules/data_lake"

  bucket_name   = var.data_bucket_name
  force_destroy = var.environment == "dev"
}

module "network" {
  source = "../../modules/network"

  name_prefix          = local.name_prefix
  region               = var.region
  vpc_cidr             = var.vpc_cidr
  private_subnets      = var.private_subnets
  allowed_bucket_names = [module.data_lake.bucket_name]
}

module "identity" {
  source = "../../modules/identity"

  name_prefix        = local.name_prefix
  data_bucket_name   = module.data_lake.bucket_name
  allowed_prefix     = var.allowed_prefix
  audit_bucket_names = [var.state_bucket_name, module.data_lake.bucket_name]
}

module "kinesis" {
  source = "../../modules/kinesis"

  name_prefix     = local.name_prefix
  shard_count     = var.kinesis_shard_count
  data_bucket_arn = module.data_lake.bucket_arn
}
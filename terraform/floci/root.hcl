# Experiment (INFRA-3): run the existing _modules against a local Floci endpoint.
# Floci: docker compose in the session dir, endpoint http://localhost:4566.
locals {
  endpoint = "http://localhost:4566"
  services = [
    "acm", "autoscaling", "cloudwatch", "cloudwatchlogs", "ec2", "eks", "elbv2",
    "iam", "kms", "route53", "s3", "sts", "ssm", "sqs", "sns", "secretsmanager",
  ]
}

generate "provider" {
  path      = "terragrunt_provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<EOF2
provider "aws" {
  region     = "us-east-1"
  access_key = "test"
  secret_key = "test"

  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
  s3_use_path_style           = true

  endpoints {
%{for s in local.services~}
    ${s} = "${local.endpoint}"
%{endfor~}
  }
}
EOF2
}

generate "versions" {
  path      = "terragrunt_versions.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<EOF2
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}
EOF2
}

remote_state {
  backend = "local"
  config = {
    path = "${get_parent_terragrunt_dir()}/.state/${path_relative_to_include()}/terraform.tfstate"
  }
  generate = {
    path      = "terragrunt_backend.tf"
    if_exists = "overwrite_terragrunt"
  }
}

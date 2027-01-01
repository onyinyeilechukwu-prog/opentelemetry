# Staging: the same design as production, toned down (not highly available, no autoscaling).
# Same security controls as production. Its own state file and its own VPC.

terraform {
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    bucket       = "otel-demo-tfstate-376541704366"
    key          = "opentelemetry/staging.tfstate"
    region       = "us-east-1"
    use_lockfile = true
  }
}

provider "aws" {
  region = "us-east-1"

  default_tags {
    tags = {
      Project     = "opentelemetry"
      Environment = "staging"
    }
  }
}

variable "admin_cidr" {
  description = "Your IP as x.x.x.x/32 (terraform.tfvars locally, the ADMIN_CIDR secret in the pipeline; never committed)"
  type        = string
  sensitive   = true
}

module "platform" {
  source = "../../modules/eks-platform"

  name     = "otel-staging"
  vpc_cidr = "10.2.0.0/16"

  # Not highly available: one NAT gateway, fixed 2 nodes
  nat_mode     = "single"
  node_desired = 2
  node_min     = 2
  node_max     = 2

  admin_cidr             = var.admin_cidr
  admin_principal_arn    = "arn:aws:iam::376541704366:user/onyinye-01"
  pipeline_principal_arn = "arn:aws:iam::376541704366:role/opentelemetry-terraform-apply"

  domain_name = "staging.onyinyeilechukwu.com"

  enable_controllers        = true
  enable_network_policy     = true
  enable_cluster_autoscaler = false
}

output "cluster_name" {
  value = module.platform.cluster_name
}

output "vpc_id" {
  value = module.platform.vpc_id
}

output "certificate_arn" {
  value = module.platform.certificate_arn
}

output "connect_kubectl" {
  value = module.platform.connect_kubectl
}

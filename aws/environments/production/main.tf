# Production: Option A. Highly available (two zones, one NAT gateway per zone),
# scalable (3 to 4 nodes with the Cluster Autoscaler) and secured. Its own state file and its own VPC.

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
    key          = "opentelemetry/production.tfstate"
    region       = "us-east-1"
    use_lockfile = true
  }
}

provider "aws" {
  region = "us-east-1"

  default_tags {
    tags = {
      Project     = "opentelemetry"
      Environment = "production"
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

  name     = "otel-production"
  vpc_cidr = "10.1.0.0/16"

  # Highly available: one NAT gateway per zone; scalable: 3 to 4 nodes
  nat_mode     = "per_az"
  node_desired = 3
  node_min     = 3
  node_max     = 4

  admin_cidr             = var.admin_cidr
  admin_principal_arn    = "arn:aws:iam::376541704366:user/onyinye-01"
  pipeline_principal_arn = "arn:aws:iam::376541704366:role/opentelemetry-terraform-apply"

  domain_name               = "onyinyeilechukwu.com"
  subject_alternative_names = ["www.onyinyeilechukwu.com"]

  enable_controllers        = true
  enable_network_policy     = true
  enable_cluster_autoscaler = true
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

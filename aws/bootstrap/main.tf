# This project's bootstrap: applied once from the laptop, before the pipeline exists.
# Uses the project-bootstrap template with the opentelemetry repo's values. Its own state file.
# The shared GitHub OIDC provider, Route 53 zone and state bucket stay with the opentelemetry-aws-docker bootstrap.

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
    key          = "opentelemetry/bootstrap.tfstate"
    region       = "us-east-1"
    use_lockfile = true
  }
}

provider "aws" {
  region = "us-east-1"

  default_tags {
    tags = {
      Project     = "opentelemetry"
      Environment = "bootstrap"
    }
  }
}

module "bootstrap" {
  source = "../modules/project-bootstrap"

  project_name       = "opentelemetry"
  github_owner       = "onyinyeilechukwu-prog"
  github_owner_id    = "272174174"
  github_repo        = "opentelemetry"
  github_repo_id     = "1519900007"
  apply_environments = ["staging", "production"]
  state_bucket_name  = "otel-demo-tfstate-376541704366"
}

output "ecr_repository_url" {
  value = module.bootstrap.ecr_repository_url
}

output "plan_role_arn" {
  value = module.bootstrap.plan_role_arn
}

output "apply_role_arn" {
  value = module.bootstrap.apply_role_arn
}

output "image_push_role_arn" {
  value = module.bootstrap.image_push_role_arn
}

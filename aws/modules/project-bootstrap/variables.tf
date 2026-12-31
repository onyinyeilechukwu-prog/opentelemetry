# Values that make this template one project's bootstrap

variable "project_name" {
  description = "Project name, used for the ECR repository and role names, e.g. opentelemetry"
  type        = string
}

variable "github_owner" {
  description = "GitHub user or organisation that owns the repo, e.g. onyinyeilechukwu-prog"
  type        = string
}

variable "github_owner_id" {
  description = "Numeric GitHub owner ID (never changes, even if the owner is renamed)"
  type        = string
}

variable "github_repo" {
  description = "GitHub repository name, e.g. opentelemetry"
  type        = string
}

variable "github_repo_id" {
  description = "Numeric GitHub repository ID (never changes, even if the repo is renamed)"
  type        = string
}

variable "apply_environments" {
  description = "GitHub environments whose jobs may run terraform apply, e.g. staging and production"
  type        = list(string)
}

variable "release_branch" {
  description = "Branch whose workflows may push images"
  type        = string
  default     = "main"
}

variable "state_bucket_name" {
  description = "Existing S3 bucket that holds Terraform state (shared, created by the first bootstrap)"
  type        = string
}

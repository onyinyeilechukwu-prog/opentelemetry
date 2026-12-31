# One project's bootstrap: its own ECR repository and the three roles its GitHub workflows use.
# Shared, one-per-account resources (the GitHub OIDC provider, the state bucket) are only looked up.

data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

data "aws_s3_bucket" "state" {
  bucket = var.state_bucket_name
}

locals {
  # GitHub's immutable subject format: repo:<owner>@<owner_id>/<repo>@<repo_id>:...
  # The numeric IDs stop a recreated or renamed repo with the same name from taking over this trust.
  subject_prefix = "repo:${var.github_owner}@${var.github_owner_id}/${var.github_repo}@${var.github_repo_id}"

  # Which GitHub workflow runs may use each role
  allowed_subjects = {
    plan  = ["${local.subject_prefix}:pull_request"]
    apply = [for env in var.apply_environments : "${local.subject_prefix}:environment:${env}"]
    push  = ["${local.subject_prefix}:ref:refs/heads/${var.release_branch}"]
  }

  # One trust policy per role, built from its allowed subjects
  trust = {
    for role, subjects in local.allowed_subjects : role => jsonencode({
      Version = "2012-10-17"
      Statement = [
        {
          Effect    = "Allow"
          Principal = { Federated = data.aws_iam_openid_connect_provider.github.arn }
          Action    = "sts:AssumeRoleWithWebIdentity"
          Condition = {
            StringEquals = {
              "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
              "token.actions.githubusercontent.com:sub" = subjects
            }
          }
        }
      ]
    })
  }
}

# ---------- ECR repository for this project's images ----------

resource "aws_ecr_repository" "this" {
  name = var.project_name

  # A tag can never be overwritten: each release gets its own tag
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }
}

# Images that lost their tag are deleted after 7 days
resource "aws_ecr_lifecycle_policy" "this" {
  repository = aws_ecr_repository.this.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Delete untagged images after 7 days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 7
        }
        action = { type = "expire" }
      }
    ]
  })
}

# ---------- Plan role: pull requests, read-only ----------

resource "aws_iam_role" "plan" {
  name               = "${var.project_name}-terraform-plan"
  assume_role_policy = local.trust["plan"]
}

resource "aws_iam_role_policy_attachment" "plan_read_only" {
  role       = aws_iam_role.plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

# terraform plan takes the state lock: it may create and delete only this project's lock files
resource "aws_iam_role_policy" "plan_state_lock" {
  name = "state-lock"
  role = aws_iam_role.plan.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:DeleteObject"]
        Resource = "${data.aws_s3_bucket.state.arn}/${var.project_name}/*.tflock"
      }
    ]
  })
}

# ---------- Apply role: only the chosen GitHub environments ----------
# Terraform creates IAM roles, networks and clusters, so this role needs broad rights;
# it is protected by being usable only from the staging and production environments.

resource "aws_iam_role" "apply" {
  name               = "${var.project_name}-terraform-apply"
  assume_role_policy = local.trust["apply"]
}

resource "aws_iam_role_policy_attachment" "apply" {
  role       = aws_iam_role.apply.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

# ---------- Image push role: release branch only, this project's repository only ----------

resource "aws_iam_role" "image_push" {
  name               = "${var.project_name}-image-push"
  assume_role_policy = local.trust["push"]
}

resource "aws_iam_role_policy" "image_push" {
  name = "push-to-${var.project_name}"
  role = aws_iam_role.image_push.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:BatchGetImage",
          "ecr:GetDownloadUrlForLayer",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
          "ecr:DescribeImages",
          "ecr:ListImages"
        ]
        Resource = aws_ecr_repository.this.arn
      }
    ]
  })
}

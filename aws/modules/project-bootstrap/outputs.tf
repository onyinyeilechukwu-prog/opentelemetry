output "ecr_repository_url" {
  description = "Where the pipeline pushes this project's images"
  value       = aws_ecr_repository.this.repository_url
}

output "plan_role_arn" {
  description = "GitHub variable TF_PLAN_ROLE_ARN (pull request plans)"
  value       = aws_iam_role.plan.arn
}

output "apply_role_arn" {
  description = "GitHub variable TF_APPLY_ROLE_ARN (staging and production applies)"
  value       = aws_iam_role.apply.arn
}

output "image_push_role_arn" {
  description = "GitHub variable IMAGE_PUSH_ROLE_ARN (pushing images from main)"
  value       = aws_iam_role.image_push.arn
}

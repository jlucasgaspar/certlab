output "role_arn" {
  description = "ARN of the CI role. Marked sensitive because it contains the account ID."
  value       = aws_iam_role.ci.arn
  sensitive   = true
}

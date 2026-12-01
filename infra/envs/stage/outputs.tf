output "ci_role_arn" {
  description = "ARN of the GitHub Actions CI role. Sensitive: it contains the account ID."
  value       = module.github_oidc.role_arn
  sensitive   = true
}

output "state_bucket" {
  description = "Pass to terraform init as -backend-config=\"bucket=...\"."
  value       = module.state_backend.bucket_name
}

output "role_arns" {
  description = "Store these as GitHub Secrets."
  value       = module.github_oidc.role_arns
}

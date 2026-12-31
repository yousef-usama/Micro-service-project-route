output "names" {
  description = "Full secret names by key."
  value       = { for key, secret in aws_secretsmanager_secret.this : key => secret.name }
}

output "read_policy_json" {
  description = "Policy that allows reading only the secrets under this prefix."
  value = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
      Resource = "arn:aws:secretsmanager:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:secret:${var.prefix}/*"
    }]
  })
}

output "arn" {
  description = "Role ARN, for the service account's annotation."
  value       = aws_iam_role.this.arn

  # Users of the role must not start before it has its permissions.
  depends_on = [aws_iam_role_policy.this, aws_iam_role_policy_attachment.this]
}

output "name" {
  description = "Cluster name."
  value       = aws_eks_cluster.this.name
}

output "oidc_provider_arn" {
  description = "ARN of the cluster's OIDC provider, for IRSA roles."
  value       = aws_iam_openid_connect_provider.cluster.arn
}

output "oidc_issuer" {
  description = "Issuer without https://, as IAM conditions expect it."
  value       = trimprefix(aws_eks_cluster.this.identity[0].oidc[0].issuer, "https://")
}

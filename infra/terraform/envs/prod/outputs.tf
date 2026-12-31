output "cluster_name" {
  description = "For aws eks update-kubeconfig."
  value       = module.eks.name
}

output "vpc_id" {
  description = "For the load balancer controller, which cannot ask the node for it."
  value       = module.vpc.vpc_id
}

output "public_subnet_cidrs" {
  description = "For the gateway's NetworkPolicy."
  value       = module.vpc.public_subnet_cidrs
}

output "service_account_role_arns" {
  description = "For the service accounts' eks.amazonaws.com/role-arn annotations."
  value       = { for name, role in module.irsa : name => role.arn }
}

output "secret_names" {
  description = "Secrets to fill from a laptop."
  value       = module.secrets.names
}

output "shop_host" {
  description = "Host name of the shop."
  value       = module.dns.fqdn
}

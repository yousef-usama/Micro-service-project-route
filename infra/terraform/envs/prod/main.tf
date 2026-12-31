# The production environment. Module calls only.

provider "aws" {
  region = var.region

  default_tags {
    # The pipeline's role may only change resources with this Project tag.
    tags = { Project = "microshop", ManagedBy = "terraform", Environment = "prod" }
  }
}

module "vpc" {
  source             = "../../modules/vpc"
  name               = "microshop"
  cidr               = "10.20.0.0/16"
  availability_zones = var.availability_zones
}

# The two modules below use each other: the cluster's add-ons need roles, and the
# roles need the cluster's OIDC provider. Terraform orders single resources, not
# whole modules, so this works as long as neither uses a module-level depends_on.
module "eks" {
  source              = "../../modules/eks"
  name                = "microshop"
  kubernetes_version  = "1.36"
  subnet_ids          = values(module.vpc.private_subnet_ids)
  node_subnet_ids     = [module.vpc.private_subnet_ids[var.availability_zones[0]]]
  api_allowed_cidrs   = var.api_allowed_cidrs
  admin_principal_arn = var.admin_principal_arn
  instance_type       = "m7i-flex.large"
  vpc_cni_role_arn    = module.irsa["vpc-cni"].arn
  ebs_csi_role_arn    = module.irsa["ebs-csi"].arn
}

module "irsa" {
  source   = "../../modules/irsa-role"
  for_each = local.service_accounts

  name               = "microshop-${each.key}"
  oidc_provider_arn  = module.eks.oidc_provider_arn
  oidc_issuer        = module.eks.oidc_issuer
  namespace          = each.value.namespace
  service_account    = each.value.service_account
  policy_json        = each.value.policy_json
  managed_policy_arn = each.value.managed_policy_arn
}

module "secrets" {
  source = "../../modules/secrets"
  prefix = "microshop"
  secrets = {
    app           = "Database, Redis, JWT, internal, admin and metrics secrets of the shop"
    ghcr-pull     = "Read-only registry login for the private images"
    grafana-admin = "Grafana admin login"
  }
}

module "dns" {
  source    = "../../modules/route53-access"
  zone_name = "yousef-usama-cloud.click"
  host      = "shop"
}

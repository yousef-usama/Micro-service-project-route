# Run once from a laptop. Creates what the pipeline needs before it can run:
# the state bucket and the two roles GitHub Actions assumes.

provider "aws" {
  region = var.region

  default_tags {
    tags = { Project = "microshop", ManagedBy = "terraform-bootstrap" }
  }
}

data "aws_caller_identity" "current" {}

locals {
  account_id   = data.aws_caller_identity.current.account_id
  state_bucket = "microshop-tfstate-${local.account_id}"
}

module "state_backend" {
  source      = "../modules/state-backend"
  bucket_name = local.state_bucket
}

module "github_oidc" {
  source             = "../modules/github-oidc"
  repository_subject = var.repository_subject

  roles = {
    microshop-ci-plan = {
      subject     = "pull_request" # forks cannot get a token
      policy_json = jsonencode({ Version = "2012-10-17", Statement = local.plan_statements })
    }
    microshop-ci-apply = {
      subject     = "environment:production" # needs a person's approval
      policy_json = jsonencode({ Version = "2012-10-17", Statement = local.apply_statements })
    }
  }
}

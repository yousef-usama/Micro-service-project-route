# Plans and applies the whole stack against a mocked AWS, to test the wiring.
mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_region" {
    defaults = { region = "eu-north-1" }
  }
  mock_data "aws_default_tags" {
    defaults = { tags = { Project = "microshop" } }
  }
  mock_data "aws_route53_zone" {
    defaults = { zone_id = "Z123" }
  }
  mock_data "aws_eks_addon_version" {
    defaults = { version = "v1.0.0-eksbuild.1" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::123456789012:role/mock" }
  }
  mock_resource "aws_iam_openid_connect_provider" {
    defaults = { arn = "arn:aws:iam::123456789012:oidc-provider/oidc.eks.eu-north-1.amazonaws.com/id/MOCK" }
  }
  mock_resource "aws_eks_cluster" {
    defaults = { identity = [{ oidc = [{ issuer = "https://oidc.eks.eu-north-1.amazonaws.com/id/MOCK" }] }] }
  }
  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 1 }
  }
}

variables {
  admin_principal_arn = "arn:aws:iam::123456789012:user/admin"
  api_allowed_cidrs   = ["203.0.113.7/32"]
}

run "whole_stack" {
  assert {
    condition     = output.cluster_name == "microshop"
    error_message = "The CI role's permissions depend on this cluster name."
  }
  assert {
    condition = toset(keys(output.service_account_role_arns)) == toset([
      "vpc-cni", "ebs-csi", "load-balancer-controller", "external-dns", "cert-manager", "external-secrets", "acm-controller",
    ])
    error_message = "A service account role is missing."
  }
  assert {
    condition     = alltrue([for name in keys(local.service_accounts) : length("microshop-${name}") <= 64])
    error_message = "IAM role names have at most 64 characters."
  }
  assert {
    condition     = output.shop_host == "shop.yousef-usama-cloud.click"
    error_message = "Unexpected host."
  }
  assert {
    condition     = !contains([for a in local.service_accounts : a.namespace], "microshop")
    error_message = "The shop's own pods must have no AWS permissions."
  }
  assert {
    condition = alltrue([
      for s in jsondecode(local.service_accounts["load-balancer-controller"].policy_json).Statement :
      try(s.Condition.ArnEquals["ec2:Vpc"] == "arn:aws:ec2:eu-north-1:123456789012:vpc/${module.vpc.vpc_id}", false)
      || try(s.Condition.Null["aws:ResourceTag/elbv2.k8s.aws/cluster"] == "false", false)
      if s.Effect == "Allow" && length([for a in flatten([s.Action]) : a if can(regex("^ec2:(Authorize|Revoke|DeleteSecurityGroup)", a))]) > 0
    ])
    error_message = "The load balancer controller may change security groups only in our VPC, or its own ones."
  }
  assert {
    condition = alltrue([
      for s in jsondecode(local.service_accounts["acm-controller"].policy_json).Statement :
      try(s.Condition.StringEquals["aws:ResourceTag/Project"] == "microshop", false)
      || (try(s.Condition.StringEquals["aws:RequestTag/Project"] == "microshop", false)
      && length(setsubtract(flatten([s.Action]), ["acm:AddTagsToCertificate", "acm:ImportCertificate"])) == 0)
      if length([for a in flatten([s.Action]) : a if !can(regex("^acm:(Describe|List)", a))]) > 0
    ])
    error_message = "The certificate controller may change only certificates with this project's tag."
  }
  assert {
    condition     = length(jsonencode(jsondecode(local.service_accounts["load-balancer-controller"].policy_json))) < 10240
    error_message = "The load balancer policy is too long for an inline policy."
  }
}

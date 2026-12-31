mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
}

run "pipeline_permissions" {
  assert {
    condition = alltrue([
      for action in flatten([for s in local.plan_statements : s.Action]) :
      can(regex("^(ec2:Describe|eks:(Describe|List)|iam:(Get|List)|route53:(Get|List)|secretsmanager:(DescribeSecret|GetResourcePolicy)|s3:)", action))
    ])
    error_message = "The plan role must be read-only."
  }
  assert {
    condition = alltrue([
      for s in local.plan_statements : endswith(s.Resource, ".tflock")
      if length(setintersection(flatten([s.Action]), ["s3:PutObject", "s3:DeleteObject"])) > 0
    ])
    error_message = "The plan role may write lock files only, not state."
  }
  assert {
    condition = alltrue([
      for action in flatten([for s in local.apply_statements : s.Action if s.Effect == "Allow"]) :
      !contains(["*", "ec2:*", "iam:*", "ec2:TerminateInstances", "ec2:StopInstances", "secretsmanager:GetSecretValue", "secretsmanager:PutSecretValue"], action)
      && !startswith(action, "route53:Change")
    ])
    error_message = "The apply role must not touch instances, secret values or DNS records."
  }
  assert {
    condition = alltrue([
      for s in local.apply_statements : try(s.Condition.StringEquals["aws:ResourceTag/Project"] == "microshop", false)
      if s.Effect == "Allow" && length([for a in flatten([s.Action]) : a if can(regex("^ec2:(Delete|Modify|Release|Replace|Detach)", a))]) > 0
    ])
    error_message = "Changing or deleting network resources must be limited to this project's tag."
  }
  assert {
    condition = anytrue([
      for s in local.apply_statements : s.Effect == "Deny" && s.Resource == "arn:aws:iam::123456789012:role/microshop-ci-*"
    ])
    error_message = "The pipeline must not be able to change its own roles."
  }
  # IAM's limit for the inline policies of a role.
  assert {
    condition     = length(jsonencode({ Version = "2012-10-17", Statement = local.apply_statements })) < 10240
    error_message = "The apply policy is too long for IAM."
  }
}

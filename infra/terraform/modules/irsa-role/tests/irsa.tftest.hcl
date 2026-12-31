mock_provider "aws" {}

variables {
  name              = "test"
  oidc_provider_arn = "arn:aws:iam::123456789012:oidc-provider/issuer.example/id/X"
  oidc_issuer       = "issuer.example/id/X"
  namespace         = "ns"
  service_account   = "sa"
  policy_json       = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
}

run "bound_to_one_service_account" {
  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["issuer.example/id/X:sub"] == "system:serviceaccount:ns:sa"
    error_message = "Only the given service account may assume the role."
  }
  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["issuer.example/id/X:aud"] == "sts.amazonaws.com"
    error_message = "The audience must be checked too."
  }
  assert {
    condition     = length(aws_iam_role_policy.this) == 1 && length(aws_iam_role_policy_attachment.this) == 0
    error_message = "Expected the inline policy only."
  }
}

run "managed_policy" {
  variables {
    policy_json        = null
    managed_policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
  }
  assert {
    condition     = length(aws_iam_role_policy.this) == 0 && length(aws_iam_role_policy_attachment.this) == 1
    error_message = "Expected the managed policy only."
  }
}

run "rejects_wildcard" {
  command = plan
  variables {
    service_account = "*"
  }
  expect_failures = [var.service_account]
}

run "rejects_role_without_policy" {
  command = plan
  variables {
    policy_json = null
  }
  expect_failures = [var.managed_policy_arn]
}

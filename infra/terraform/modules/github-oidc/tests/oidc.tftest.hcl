mock_provider "aws" {}

variables {
  repository_subject = "repo:owner@1/repo@2"
  roles = {
    plan = { subject = "pull_request", policy_json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
}

run "trusts_one_repository" {
  assert {
    condition = jsondecode(aws_iam_role.this["plan"].assume_role_policy).Statement[0].Condition.StringEquals == {
      "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
      "token.actions.githubusercontent.com:sub" = "repo:owner@1/repo@2:pull_request"
    }
    error_message = "Only this repository and event may assume the role."
  }
}

run "rejects_wildcard_subject" {
  command = plan
  variables {
    roles = { bad = { subject = "*", policy_json = "{}" } }
  }
  expect_failures = [var.roles]
}

run "rejects_old_subject_format" {
  command = plan
  variables {
    repository_subject = "repo:owner/repo"
  }
  expect_failures = [var.repository_subject]
}

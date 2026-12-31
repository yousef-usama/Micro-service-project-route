mock_provider "aws" {
  mock_data "aws_region" {
    defaults = { region = "eu-north-1" }
  }
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
}

variables {
  prefix  = "test"
  secrets = { app = "App secrets", other = "Other" }
}

run "names_and_read_policy" {
  assert {
    condition     = output.names == { app = "test/app", other = "test/other" }
    error_message = "Secret names must carry the prefix."
  }
  assert {
    condition     = jsondecode(output.read_policy_json).Statement[0].Resource == "arn:aws:secretsmanager:eu-north-1:123456789012:secret:test/*"
    error_message = "Only secrets under the prefix may be read."
  }
  assert {
    condition     = alltrue([for s in aws_secretsmanager_secret.this : s.recovery_window_in_days == 0])
    error_message = "With a recovery window, a rebuild fails because the name is still taken."
  }
}

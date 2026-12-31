data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

# Containers only. The values are written from a laptop, so they never enter
# Terraform's state or a pipeline log.
resource "aws_secretsmanager_secret" "this" {
  #checkov:skip=CKV_AWS_149:Encrypted with the AWS-managed key. A customer key costs $1 a month
  #checkov:skip=CKV2_AWS_57:The app reads its secrets once at startup, so automatic rotation would break it
  for_each = var.secrets

  name                    = "${var.prefix}/${each.key}"
  description             = each.value
  recovery_window_in_days = 0 # a deleted cluster can be rebuilt at once under the same names
}

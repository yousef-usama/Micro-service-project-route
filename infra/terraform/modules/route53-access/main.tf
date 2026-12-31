data "aws_route53_zone" "this" {
  name = var.zone_name
}

locals {
  fqdn     = "${var.host}.${var.zone_name}"
  zone_arn = "arn:aws:route53:::hostedzone/${data.aws_route53_zone.this.zone_id}"

  read_statements = [
    {
      Effect   = "Allow"
      Action   = ["route53:ListHostedZones", "route53:ListHostedZonesByName"]
      Resource = "*"
    },
    {
      Effect   = "Allow"
      Action   = ["route53:ListResourceRecordSets", "route53:ListTagsForResources", "route53:ListTagsForResource"]
      Resource = local.zone_arn
    },
    {
      Effect   = "Allow"
      Action   = "route53:GetChange"
      Resource = "arn:aws:route53:::change/*"
    },
  ]
}

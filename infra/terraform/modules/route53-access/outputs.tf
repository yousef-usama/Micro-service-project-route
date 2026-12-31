output "fqdn" {
  description = "Full host name of the site."
  value       = local.fqdn
}

# ForAllValues is also true when the key is missing, so Null requires it.
output "external_dns_policy_json" {
  description = "Policy for ExternalDNS: this host and its ownership records."
  value = jsonencode({
    Version = "2012-10-17"
    Statement = concat(local.read_statements, [{
      Effect   = "Allow"
      Action   = "route53:ChangeResourceRecordSets"
      Resource = local.zone_arn
      Condition = {
        "ForAllValues:StringEquals" = {
          # ExternalDNS puts the record type before the name. A wildcard would also
          # match other hosts, such as a-other-shop.
          "route53:ChangeResourceRecordSetsNormalizedRecordNames" = [
            local.fqdn,
            "${var.txt_prefix}${local.fqdn}",
            "${var.txt_prefix}a-${local.fqdn}",
            "${var.txt_prefix}aaaa-${local.fqdn}",
            "${var.txt_prefix}cname-${local.fqdn}",
          ]
        }
        Null = { "route53:ChangeResourceRecordSetsNormalizedRecordNames" = "false" }
      }
    }])
  })
}

output "cert_manager_policy_json" {
  description = "Policy for cert-manager: only this host's DNS challenge record."
  value = jsonencode({
    Version = "2012-10-17"
    Statement = concat(local.read_statements, [{
      Effect   = "Allow"
      Action   = "route53:ChangeResourceRecordSets"
      Resource = local.zone_arn
      Condition = {
        "ForAllValues:StringEquals" = {
          "route53:ChangeResourceRecordSetsNormalizedRecordNames" = ["_acme-challenge.${local.fqdn}"]
          "route53:ChangeResourceRecordSetsRecordTypes"           = ["TXT"]
        }
        Null = { "route53:ChangeResourceRecordSetsNormalizedRecordNames" = "false" }
      }
    }])
  })
}

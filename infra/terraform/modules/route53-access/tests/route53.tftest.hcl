mock_provider "aws" {
  mock_data "aws_route53_zone" {
    defaults = { zone_id = "Z123" }
  }
}

variables {
  zone_name = "example.com"
  host      = "shop"
}

run "external_dns_policy" {
  assert {
    condition = one([
      for s in jsondecode(output.external_dns_policy_json).Statement : s if s.Action == "route53:ChangeResourceRecordSets"
      ]).Condition["ForAllValues:StringEquals"]["route53:ChangeResourceRecordSetsNormalizedRecordNames"] == [
      "shop.example.com", "_externaldns.shop.example.com",
      "_externaldns.a-shop.example.com", "_externaldns.aaaa-shop.example.com", "_externaldns.cname-shop.example.com",
    ]
    error_message = "ExternalDNS may only change the shop's records."
  }
  assert {
    condition = alltrue([
      for s in jsondecode(output.external_dns_policy_json).Statement :
      s.Resource == "arn:aws:route53:::hostedzone/Z123" && s.Condition.Null["route53:ChangeResourceRecordSetsNormalizedRecordNames"] == "false"
      if s.Action == "route53:ChangeResourceRecordSets"
    ])
    error_message = "Changes must be limited to the zone and require a record name."
  }
}

run "cert_manager_policy" {
  assert {
    condition = one([
      for s in jsondecode(output.cert_manager_policy_json).Statement : s if s.Action == "route53:ChangeResourceRecordSets"
      ]).Condition["ForAllValues:StringEquals"] == {
      "route53:ChangeResourceRecordSetsNormalizedRecordNames" = ["_acme-challenge.shop.example.com"]
      "route53:ChangeResourceRecordSetsRecordTypes"           = ["TXT"]
    }
    error_message = "cert-manager may only change its own TXT record."
  }
}

run "rejects_wildcard_host" {
  command = plan
  variables {
    host = "*"
  }
  expect_failures = [var.host]
}

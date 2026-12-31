# Every Kubernetes service account with AWS permissions. The shop's own pods have none.
data "aws_caller_identity" "current" {}

locals {
  service_accounts = {
    vpc-cni = {
      namespace          = "kube-system"
      service_account    = "aws-node"
      policy_json        = null
      managed_policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
    }
    ebs-csi = {
      namespace          = "kube-system"
      service_account    = "ebs-csi-controller-sa"
      policy_json        = null
      managed_policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
    }
    load-balancer-controller = {
      namespace          = "kube-system"
      service_account    = "aws-load-balancer-controller"
      policy_json        = file("${path.module}/policies/aws-load-balancer-controller.json")
      managed_policy_arn = null
    }
    external-dns = {
      namespace          = "external-dns"
      service_account    = "external-dns"
      policy_json        = module.dns.external_dns_policy_json
      managed_policy_arn = null
    }
    cert-manager = {
      namespace          = "cert-manager"
      service_account    = "cert-manager"
      policy_json        = module.dns.cert_manager_policy_json
      managed_policy_arn = null
    }
    external-secrets = {
      namespace          = "external-secrets"
      service_account    = "external-secrets"
      policy_json        = module.secrets.read_policy_json
      managed_policy_arn = null
    }
    acm-controller = {
      namespace       = "ack-system"
      service_account = "ack-acm-controller"
      policy_json = jsonencode({
        Version = "2012-10-17"
        Statement = [
          {
            Effect = "Allow"
            Action = [
              "acm:AddTagsToCertificate",
              "acm:DeleteCertificate",
              "acm:DescribeCertificate",
              "acm:ImportCertificate",
              "acm:ListTagsForCertificate",
              "acm:RemoveTagsFromCertificate",
              "acm:UpdateCertificateOptions",
            ]
            Resource = "arn:aws:acm:${var.region}:${data.aws_caller_identity.current.account_id}:certificate/*"
          },
          {
            Effect   = "Allow"
            Action   = "acm:ListCertificates"
            Resource = "*"
          },
        ]
      })
      managed_policy_arn = null
    }
  }
}

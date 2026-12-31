# Every Kubernetes service account with AWS permissions. The shop's own pods have none.
data "aws_caller_identity" "current" {}

locals {
  certificates = "arn:aws:acm:${var.region}:${data.aws_caller_identity.current.account_id}:certificate/*"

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
      namespace       = "kube-system"
      service_account = "aws-load-balancer-controller"
      # The upstream policy, with security group rules limited to our own VPC.
      # Its load balancer statements are not limited to one cluster. That is fine
      # while the other project in this account uses no AWS load balancer.
      # Not templatefile(): Checkov then skips checks on the modules without a warning.
      policy_json = replace(
        file("${path.module}/policies/aws-load-balancer-controller.json"), "VPC_ARN",
        "arn:aws:ec2:${var.region}:${data.aws_caller_identity.current.account_id}:vpc/${module.vpc.vpc_id}"
      )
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
      # The Certificate resource in the cluster must set the tag Project=microshop.
      policy_json = jsonencode({
        Version = "2012-10-17"
        Statement = [
          {
            # A first import, which sets the tag. ACM has no condition that limits
            # tagging to new certificates, so this could also tag an existing one.
            Sid       = "ImportWithTag"
            Effect    = "Allow"
            Action    = ["acm:AddTagsToCertificate", "acm:ImportCertificate"]
            Resource  = local.certificates
            Condition = { StringEquals = { "aws:RequestTag/Project" = "microshop" } }
          },
          {
            # Renewals import again without tags, so they need the existing tag.
            Sid    = "ChangeOwnCertificates"
            Effect = "Allow"
            Action = [
              "acm:AddTagsToCertificate",
              "acm:DeleteCertificate",
              "acm:ImportCertificate",
              "acm:RemoveTagsFromCertificate",
              "acm:UpdateCertificateOptions",
            ]
            Resource  = local.certificates
            Condition = { StringEquals = { "aws:ResourceTag/Project" = "microshop" } }
          },
          {
            Effect   = "Allow"
            Action   = ["acm:DescribeCertificate", "acm:ListTagsForCertificate"]
            Resource = local.certificates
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

# The account also runs another project. The apply role may create resources, but
# only change or delete those tagged Project=microshop or named microshop-*.
#
# Limit to know about: a role that can create IAM roles could give a new role more
# rights than it has itself. That is why it needs approval in the production
# environment, and cannot change the CI roles.

locals {
  iam_prefix = "arn:aws:iam::${local.account_id}"
  ec2_prefix = "arn:aws:ec2:${var.region}:${local.account_id}"
  eks_prefix = "arn:aws:eks:${var.region}:${local.account_id}"
  own_tag    = { StringEquals = { "aws:ResourceTag/Project" = "microshop" } }
  # Also true for a resource without the tag.
  not_own_tag = { StringNotEquals = { "aws:ResourceTag/Project" = "microshop" } }
  in_region   = { StringEquals = { "aws:RequestedRegion" = var.region } }

  state_statements = [
    {
      Sid      = "ListState"
      Effect   = "Allow"
      Action   = "s3:ListBucket"
      Resource = "arn:aws:s3:::${local.state_bucket}"
    },
    {
      Sid      = "ReadState"
      Effect   = "Allow"
      Action   = "s3:GetObject"
      Resource = "arn:aws:s3:::${local.state_bucket}/prod/*"
    },
    {
      Sid      = "LockState"
      Effect   = "Allow"
      Action   = ["s3:PutObject", "s3:DeleteObject"]
      Resource = "arn:aws:s3:::${local.state_bucket}/prod/*.tflock"
    },
  ]

  # Descriptions only: no secret values and no other bucket's content.
  read_statement = {
    Sid    = "ReadInfrastructure"
    Effect = "Allow"
    Action = [
      "ec2:Describe*",
      "eks:Describe*",
      "eks:List*",
      "iam:GetOpenIDConnectProvider",
      "iam:GetRole",
      "iam:GetRolePolicy",
      "iam:ListAttachedRolePolicies",
      "iam:ListInstanceProfilesForRole",
      "iam:ListOpenIDConnectProviders",
      "iam:ListRolePolicies",
      "route53:GetHostedZone",
      "route53:ListHostedZones",
      "route53:ListHostedZonesByName",
      "route53:ListTagsForResource",
      "secretsmanager:DescribeSecret",
      "secretsmanager:GetResourcePolicy",
    ]
    Resource = "*"
  }

  plan_statements = concat(local.state_statements, [local.read_statement])

  apply_statements = concat(local.state_statements, [
    local.read_statement,
    {
      Sid      = "WriteState"
      Effect   = "Allow"
      Action   = "s3:PutObject"
      Resource = "arn:aws:s3:::${local.state_bucket}/prod/*.tfstate"
    },
    {
      # EKS checks RunInstances when a node group uses a launch template.
      Sid    = "CreateNetworkAndTemplate"
      Effect = "Allow"
      Action = [
        "ec2:AllocateAddress",
        "ec2:CreateInternetGateway",
        "ec2:CreateLaunchTemplate",
        "ec2:CreateNatGateway",
        "ec2:CreateRouteTable",
        "ec2:CreateSubnet",
        "ec2:CreateVpc",
        "ec2:CreateVpcEndpoint",
        "ec2:RunInstances",
      ]
      Resource  = "*"
      Condition = local.in_region
    },
    {
      # A new resource has no tag yet, so the statement above cannot require one.
      # These two keep new resources out of the other project's network.
      Sid    = "KeepOutOfOtherVpcs"
      Effect = "Deny"
      Action = [
        "ec2:CreateNatGateway",
        "ec2:CreateRouteTable",
        "ec2:CreateSubnet",
        "ec2:CreateVpcEndpoint",
      ]
      Resource  = "${local.ec2_prefix}:vpc/*"
      Condition = local.not_own_tag
    },
    {
      Sid    = "KeepOutOfOtherSubnets"
      Effect = "Deny"
      Action = [
        "ec2:CreateNatGateway",
        "ec2:CreateVpcEndpoint",
        "ec2:RunInstances",
      ]
      Resource = [
        "${local.ec2_prefix}:elastic-ip/*",
        "${local.ec2_prefix}:route-table/*",
        "${local.ec2_prefix}:subnet/*",
      ]
      Condition = local.not_own_tag
    },
    {
      Sid      = "TagOnCreate"
      Effect   = "Allow"
      Action   = "ec2:CreateTags"
      Resource = "${local.ec2_prefix}:*/*"
      Condition = {
        StringEquals = {
          "ec2:CreateAction" = [
            "AllocateAddress",
            "CreateInternetGateway",
            "CreateLaunchTemplate",
            "CreateNatGateway",
            "CreateRouteTable",
            "CreateSubnet",
            "CreateVpc",
            "CreateVpcEndpoint",
            "RunInstances",
          ]
        }
      }
    },
    {
      Sid    = "ChangeOwnNetworkAndTemplate"
      Effect = "Allow"
      Action = [
        "ec2:AssociateRouteTable",
        "ec2:AttachInternetGateway",
        "ec2:CreateLaunchTemplateVersion",
        "ec2:CreateRoute",
        "ec2:CreateTags",
        "ec2:DeleteInternetGateway",
        "ec2:DeleteLaunchTemplate",
        "ec2:DeleteLaunchTemplateVersions",
        "ec2:DeleteNatGateway",
        "ec2:DeleteRoute",
        "ec2:DeleteRouteTable",
        "ec2:DeleteSubnet",
        "ec2:DeleteTags",
        "ec2:DeleteVpc",
        "ec2:DeleteVpcEndpoints",
        "ec2:DetachInternetGateway",
        "ec2:DisassociateAddress",
        "ec2:DisassociateRouteTable",
        "ec2:ModifyLaunchTemplate",
        "ec2:ModifySubnetAttribute",
        "ec2:ModifyVpcAttribute",
        "ec2:ModifyVpcEndpoint",
        "ec2:ReleaseAddress",
        "ec2:ReplaceRoute",
        "ec2:ReplaceRouteTableAssociation",
      ]
      Resource  = "${local.ec2_prefix}:*/*"
      Condition = local.own_tag
    },
    {
      Sid    = "ManageCluster"
      Effect = "Allow"
      Action = "eks:*"
      Resource = [
        "${local.eks_prefix}:cluster/microshop",
        "${local.eks_prefix}:nodegroup/microshop/*",
        "${local.eks_prefix}:addon/microshop/*",
        "${local.eks_prefix}:access-entry/microshop/*",
      ]
    },
    {
      Sid    = "ManageOwnRoles"
      Effect = "Allow"
      Action = [
        "iam:AttachRolePolicy",
        "iam:CreateRole",
        "iam:DeleteRole",
        "iam:DeleteRolePolicy",
        "iam:DetachRolePolicy",
        "iam:PutRolePolicy",
        "iam:TagRole",
        "iam:UntagRole",
        "iam:UpdateAssumeRolePolicy",
        "iam:UpdateRole",
        "iam:UpdateRoleDescription",
      ]
      Resource = "${local.iam_prefix}:role/microshop-*"
    },
    {
      Sid      = "KeepCiRolesUnchanged"
      Effect   = "Deny"
      Action   = ["iam:Attach*", "iam:Create*", "iam:Delete*", "iam:Detach*", "iam:PassRole", "iam:Put*", "iam:Update*"]
      Resource = "${local.iam_prefix}:role/microshop-ci-*"
    },
    {
      Sid       = "PassClusterRoles"
      Effect    = "Allow"
      Action    = "iam:PassRole"
      Resource  = "${local.iam_prefix}:role/microshop-*"
      Condition = { StringEquals = { "iam:PassedToService" = ["eks.amazonaws.com", "ec2.amazonaws.com"] } }
    },
    {
      Sid    = "ManageClusterOidcProvider"
      Effect = "Allow"
      Action = [
        "iam:CreateOpenIDConnectProvider",
        "iam:DeleteOpenIDConnectProvider",
        "iam:TagOpenIDConnectProvider",
        "iam:UntagOpenIDConnectProvider",
        "iam:UpdateOpenIDConnectProviderThumbprint",
      ]
      Resource = "${local.iam_prefix}:oidc-provider/oidc.eks.${var.region}.amazonaws.com/*"
    },
    {
      Sid      = "CreateEksServiceRoles"
      Effect   = "Allow"
      Action   = "iam:CreateServiceLinkedRole"
      Resource = "${local.iam_prefix}:role/aws-service-role/*"
      Condition = {
        StringEquals = { "iam:AWSServiceName" = ["eks.amazonaws.com", "eks-nodegroup.amazonaws.com"] }
      }
    },
    {
      # The pipeline cannot read a value or change an existing secret's value. IAM
      # cannot stop CreateSecret from including one, so a replaced secret could
      # hold a value the pipeline chose. Without UpdateSecret, a new description
      # has to be applied from a laptop.
      Sid    = "ManageSecretContainers"
      Effect = "Allow"
      Action = [
        "secretsmanager:CreateSecret",
        "secretsmanager:DeleteSecret",
        "secretsmanager:TagResource",
        "secretsmanager:UntagResource",
      ]
      Resource = "arn:aws:secretsmanager:${var.region}:${local.account_id}:secret:microshop/*"
    },
  ])
}

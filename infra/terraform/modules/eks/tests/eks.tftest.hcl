mock_provider "aws" {
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::123456789012:role/mock" }
  }
  mock_resource "aws_iam_openid_connect_provider" {
    defaults = { arn = "arn:aws:iam::123456789012:oidc-provider/oidc.eks.eu-north-1.amazonaws.com/id/MOCK" }
  }
  mock_resource "aws_eks_cluster" {
    defaults = { identity = [{ oidc = [{ issuer = "https://oidc.eks.eu-north-1.amazonaws.com/id/MOCK" }] }] }
  }
  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 1 }
  }
  mock_data "aws_eks_addon_version" {
    defaults = { version = "v1.0.0-eksbuild.1" }
  }
  mock_data "aws_default_tags" {
    defaults = { tags = { Project = "microshop" } }
  }
}

variables {
  name                = "test"
  kubernetes_version  = "1.36"
  subnet_ids          = ["subnet-a", "subnet-b"]
  node_subnet_ids     = ["subnet-a"]
  api_allowed_cidrs   = ["203.0.113.7/32"]
  admin_principal_arn = "arn:aws:iam::123456789012:user/admin"
  instance_type       = "m7i-flex.large"
  vpc_cni_role_arn    = "arn:aws:iam::123456789012:role/cni"
  ebs_csi_role_arn    = "arn:aws:iam::123456789012:role/ebs"
}

run "cluster_access" {
  assert {
    condition     = tolist(aws_eks_cluster.this.vpc_config[0].public_access_cidrs) == tolist(["203.0.113.7/32"])
    error_message = "Only the given address may reach the API."
  }
  assert {
    condition     = aws_eks_cluster.this.access_config[0].authentication_mode == "API" && !aws_eks_cluster.this.access_config[0].bootstrap_cluster_creator_admin_permissions
    error_message = "The pipeline must not become cluster administrator."
  }
  assert {
    condition     = aws_eks_access_entry.admin.principal_arn == var.admin_principal_arn
    error_message = "The administrator needs an access entry."
  }
  assert {
    condition     = aws_eks_cluster.this.upgrade_policy[0].support_type == "STANDARD"
    error_message = "Extended support costs six times more."
  }
  assert {
    condition     = output.oidc_issuer == "oidc.eks.eu-north-1.amazonaws.com/id/MOCK"
    error_message = "IAM conditions need the issuer without https://."
  }
}

run "nodes" {
  assert {
    condition     = aws_launch_template.node.metadata_options[0].http_tokens == "required" && aws_launch_template.node.metadata_options[0].http_put_response_hop_limit == 1
    error_message = "Pods must not reach the node's credentials."
  }
  assert {
    condition     = tobool(aws_launch_template.node.block_device_mappings[0].ebs[0].encrypted)
    error_message = "Node disks must be encrypted."
  }
  assert {
    condition     = strcontains(base64decode(aws_launch_template.node.user_data), "maxPods: 110")
    error_message = "Without this a node stops at 29 pods."
  }
  assert {
    condition     = startswith(base64decode(aws_launch_template.node.user_data), "MIME-Version")
    error_message = "EKS rejects user data that does not start with the MIME header."
  }
  assert {
    condition     = aws_eks_node_group.this.scaling_config[0].desired_size == 1 && aws_eks_node_group.this.scaling_config[0].max_size == 2
    error_message = "The budget covers one node, plus one during an update."
  }
  assert {
    condition     = !contains([for a in aws_iam_role_policy_attachment.node : a.policy_arn], "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy")
    error_message = "Network permissions belong to the add-on's role."
  }
}

run "addons" {
  assert {
    condition     = jsondecode(aws_eks_addon.before_nodes["vpc-cni"].configuration_values).enableNetworkPolicy == "true"
    error_message = "Without this, NetworkPolicies are ignored."
  }
  assert {
    condition     = jsondecode(aws_eks_addon.before_nodes["vpc-cni"].configuration_values).env.ENABLE_PREFIX_DELEGATION == "true"
    error_message = "110 pods need prefix delegation."
  }
  assert {
    condition     = toset(concat(keys(aws_eks_addon.before_nodes), keys(aws_eks_addon.after_nodes))) == toset(["vpc-cni", "kube-proxy", "coredns", "metrics-server", "aws-ebs-csi-driver"])
    error_message = "An add-on is missing."
  }
}

run "rejects_open_api" {
  command = plan
  variables {
    api_allowed_cidrs = ["0.0.0.0/0"]
  }
  expect_failures = [var.api_allowed_cidrs]
}

run "rejects_nodes_in_two_zones" {
  command = plan
  variables {
    node_subnet_ids = ["subnet-a", "subnet-b"]
  }
  expect_failures = [var.node_subnet_ids]
}

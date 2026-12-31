locals {
  addons_before_nodes = {
    vpc-cni = {
      role_arn = var.vpc_cni_role_arn
      configuration = {
        enableNetworkPolicy = "true"
        env = {
          ENABLE_PREFIX_DELEGATION = "true"
          WARM_PREFIX_TARGET       = "1"
        }
      }
    }
    kube-proxy = { role_arn = null, configuration = null }
  }

  addons_after_nodes = {
    coredns            = null
    metrics-server     = null
    aws-ebs-csi-driver = var.ebs_csi_role_arn
  }
}

# The version AWS recommends for this Kubernetes version.
data "aws_eks_addon_version" "this" {
  for_each = toset(concat(keys(local.addons_before_nodes), keys(local.addons_after_nodes)))

  addon_name         = each.value
  kubernetes_version = aws_eks_cluster.this.version
}

resource "aws_eks_addon" "before_nodes" {
  for_each = local.addons_before_nodes

  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = each.key
  addon_version               = data.aws_eks_addon_version.this[each.key].version
  service_account_role_arn    = each.value.role_arn
  configuration_values        = each.value.configuration == null ? null : jsonencode(each.value.configuration)
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
}

resource "aws_eks_addon" "after_nodes" {
  for_each = local.addons_after_nodes

  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = each.key
  addon_version               = data.aws_eks_addon_version.this[each.key].version
  service_account_role_arn    = each.value
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  depends_on = [aws_eks_node_group.this]
}

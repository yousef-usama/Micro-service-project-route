variable "name" {
  description = "Cluster name."
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes version. Keep it in standard support: extended support costs more."
  type        = string
}

variable "subnet_ids" {
  description = "Private subnets for the control plane's network interfaces, in at least two zones."
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "EKS needs subnets in at least two zones."
  }
}

variable "node_subnet_ids" {
  description = "Subnets for the nodes. One zone only, so a replaced node can reattach the Postgres disk."
  type        = list(string)

  validation {
    condition     = length(var.node_subnet_ids) == 1
    error_message = "Use exactly one subnet: EBS volumes cannot move between zones."
  }
}

variable "api_allowed_cidrs" {
  description = "Addresses that may reach the Kubernetes API from the internet."
  type        = list(string)

  validation {
    condition = length(var.api_allowed_cidrs) > 0 && alltrue([
      for cidr in var.api_allowed_cidrs : can(cidrhost(cidr, 0)) && tonumber(split("/", cidr)[1]) >= 24
    ])
    error_message = "Give at least one range, each /24 or smaller. The API must not be open to the internet."
  }
}

variable "admin_principal_arn" {
  description = "IAM user or role that administers the cluster."
  type        = string
}

variable "instance_type" {
  description = "Node instance type."
  type        = string
}

variable "node_count" {
  description = "Number of nodes."
  type        = number
  default     = 1
}

variable "node_disk_gb" {
  description = "Root disk size of a node."
  type        = number
  default     = 30
}

variable "vpc_cni_role_arn" {
  description = "IAM role for the VPC CNI add-on."
  type        = string
}

variable "ebs_csi_role_arn" {
  description = "IAM role for the EBS CSI driver add-on."
  type        = string
}

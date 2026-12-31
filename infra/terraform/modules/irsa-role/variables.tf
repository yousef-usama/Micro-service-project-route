variable "name" {
  description = "Role name."
  type        = string
}

variable "oidc_provider_arn" {
  description = "ARN of the cluster's OIDC provider."
  type        = string
}

variable "oidc_issuer" {
  description = "The provider's issuer, without https://."
  type        = string
}

variable "namespace" {
  description = "Namespace of the service account."
  type        = string
}

variable "service_account" {
  description = "The only service account that may assume the role."
  type        = string

  validation {
    condition     = !strcontains(var.service_account, "*") && !strcontains(var.namespace, "*")
    error_message = "Wildcards would let other pods assume this role."
  }
}

variable "policy_json" {
  description = "Permissions policy as JSON."
  type        = string
  default     = null
}

variable "managed_policy_arn" {
  description = "AWS managed policy to attach instead of policy_json."
  type        = string
  default     = null

  validation {
    condition     = (var.managed_policy_arn == null) != (var.policy_json == null)
    error_message = "Set exactly one of policy_json and managed_policy_arn."
  }
}

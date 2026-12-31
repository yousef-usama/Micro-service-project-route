variable "region" {
  description = "AWS region."
  type        = string
  default     = "eu-north-1"
}

variable "availability_zones" {
  description = "Zones of the VPC. The nodes run in the first one."
  type        = list(string)
  default     = ["eu-north-1a", "eu-north-1b"]
}

variable "admin_principal_arn" {
  description = "IAM user or role that administers the cluster. Not committed."
  type        = string
}

variable "api_allowed_cidrs" {
  description = "Addresses that may reach the Kubernetes API. Not committed."
  type        = list(string)
}

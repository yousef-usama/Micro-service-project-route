variable "name" {
  description = "Prefix for resource names."
  type        = string
}

variable "cidr" {
  description = "Address range of the VPC. Subnets are /20 blocks inside it."
  type        = string

  validation {
    condition     = can(cidrsubnet(var.cidr, 4, 15)) && tonumber(split("/", var.cidr)[1]) == 16
    error_message = "Use a valid /16 range."
  }
}

variable "availability_zones" {
  description = "Two zones: EKS and the load balancer both need at least two."
  type        = list(string)

  validation {
    condition     = length(distinct(var.availability_zones)) == 2
    error_message = "Give exactly two different zones."
  }
}

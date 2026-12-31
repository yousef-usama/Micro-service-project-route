variable "zone_name" {
  description = "Existing hosted zone. This module reads it and never changes it."
  type        = string
}

variable "host" {
  description = "The only host name, below the zone, that the policies allow to change."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.host))
    error_message = "Use a single label without wildcards. The zone also holds other people's records."
  }
}

variable "txt_prefix" {
  description = "Prefix of ExternalDNS ownership records. Must match its --txt-prefix."
  type        = string
  default     = "_externaldns."
}

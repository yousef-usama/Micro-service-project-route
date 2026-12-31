variable "repository_subject" {
  description = "Start of the token subject for this repository, in GitHub's format with numeric IDs."
  type        = string

  validation {
    condition     = can(regex("^repo:[^*:@]+@[0-9]+/[^*:@]+@[0-9]+$", var.repository_subject))
    error_message = "Use repo:<owner>@<owner id>/<repo>@<repo id>, without wildcards."
  }
}

variable "roles" {
  description = "CI roles: who may assume each one (the end of the subject) and what it may do."
  type = map(object({
    subject     = string
    policy_json = string
  }))

  validation {
    condition     = alltrue([for role in var.roles : !strcontains(role.subject, "*")])
    error_message = "Wildcard subjects would let any branch or pull request assume the role."
  }
}

variable "region" {
  description = "AWS region."
  type        = string
  default     = "eu-north-1"
}

variable "repository_subject" {
  description = "This repository in GitHub's token subject format."
  type        = string
  default     = "repo:yousef-usama@267386812/Micro-service-project-route@1518256378"
}

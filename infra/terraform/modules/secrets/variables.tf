variable "prefix" {
  description = "Path prefix of the secret names."
  type        = string
}

variable "secrets" {
  description = "Secret names and what each one holds."
  type        = map(string)
}

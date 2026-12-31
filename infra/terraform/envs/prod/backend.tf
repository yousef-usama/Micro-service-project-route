terraform {
  # The bucket name contains the account ID, so it is passed to terraform init:
  #   -backend-config="bucket=<state bucket>"
  backend "s3" {
    key          = "prod/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true # S3-native locking, no DynamoDB table
  }
}

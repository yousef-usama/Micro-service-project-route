terraform {
  # This configuration creates its own state bucket. For a first run, remove this
  # file, apply, put it back, and run:
  #   terraform init -migrate-state -backend-config="bucket=<state bucket>"
  # The pipeline's roles can only read prod/, not this state.
  backend "s3" {
    key          = "bootstrap/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}

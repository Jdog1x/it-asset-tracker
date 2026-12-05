# Remote state in the bucket created by ./bootstrap.
# - encrypt:      state is encrypted at rest (it will contain the generated DB password)
# - use_lockfile: S3-native locking stops two applies running at once
# Backend blocks can't use variables, so these values are literal. None of them are secrets.
terraform {
  backend "s3" {
    bucket       = "it-asset-tracker-tfstate-839601440527"
    key          = "it-asset-tracker/dev/terraform.tfstate"
    region       = "us-east-2"
    encrypt      = true
    use_lockfile = true
  }
}

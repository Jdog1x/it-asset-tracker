terraform {
  # 1.10+: S3-native state locking (no DynamoDB). 1.11+: write-only arguments, so the
  # DB password never lands in state.
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9"
    }
  }
}

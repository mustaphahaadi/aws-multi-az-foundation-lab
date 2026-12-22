terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # bucket, region and key are supplied by `make init` from the bootstrap
  # stack's outputs, so no account-specific value is committed.
  backend "s3" {
    encrypt      = true
    use_lockfile = true # S3-native state locking; no DynamoDB table needed
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}

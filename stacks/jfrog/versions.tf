terraform {
  required_version = ">= 1.9.0"

  required_providers {
    artifactory = {
      source  = "jfrog/artifactory"
      version = "12.11.14"
    }
    platform = {
      source  = "jfrog/platform"
      version = "2.2.11"
    }
    project = {
      source  = "jfrog/project"
      version = "1.9.9"
    }
    xray = {
      source  = "jfrog/xray"
      version = "3.1.13"
    }
  }

  # Partial configuration. Values are in environments/factory/backend.hcl.
  # Credentials come from AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY, which the
  # plan and apply jobs set from S3_ACCESS_KEY_ID / S3_SECRET_ACCESS_KEY.
  # Same bucket as terraform-sample. This stack uses its own state key.
  backend "s3" {}
}

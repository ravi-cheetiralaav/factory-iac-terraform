terraform {
  required_version = ">= 1.9.0"

  required_providers {
    gitlab = {
      source  = "gitlabhq/gitlab"
      version = "19.5.0"
    }
  }

  # Partial configuration. Values are in environments/factory/backend-gitlab.hcl.
  # Same bucket as the Artifactory stack. This stack uses its own state key.
  # Credentials come from S3_ACCESS_KEY_ID / S3_SECRET_ACCESS_KEY via the plan
  # and apply jobs.
  backend "s3" {}
}

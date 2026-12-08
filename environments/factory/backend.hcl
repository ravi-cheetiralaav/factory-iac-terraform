bucket = "ami2ytv-bkt-c-fac-tfstate"
key    = "factory-iac-artifactory/factory/terraform.tfstate"
region = "us-east-1"

endpoints = {
  s3 = "https://objectstorage.gdc-solutions-org.us-west10-a.google.gdch.test"
}

use_path_style              = true
skip_credentials_validation = true
skip_metadata_api_check     = true
skip_region_validation      = true
skip_requesting_account_id  = true
skip_s3_checksum            = true

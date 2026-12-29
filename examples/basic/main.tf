terraform {
  required_version = ">= 1.11.0"
}

provider "aws" {
  region = "us-east-1"
}

module "ray_security" {
  source  = "ray-security/ray-integrations/aws"
  version = "~> 1.2"

  external_id = "REPLACE_ME" # from the Ray Security setup screen

  # Optional, see the README
  # account_id               = "123456789012"
  # s3_bucket_names          = ["my-data-bucket", "my-logs-bucket"]
  # include_kms_permissions  = true
  # enable_remediation       = true
  # remediation_bucket_names = ["my-data-bucket"]
  # access_analyzer_regions  = ["us-east-1"]
  # enable_identity_center   = true
}

data "aws_caller_identity" "current" {
  count = var.account_id == null ? 0 : 1

  lifecycle {
    postcondition {
      condition     = self.account_id == var.account_id
      error_message = "These AWS credentials are for account ${self.account_id}, but account_id is ${var.account_id}. Sign in to ${var.account_id} (check with aws sts get-caller-identity) and run terraform apply again."
    }
  }
}

locals {
  trust_vault = length(var.wiper_names) > 0
}

resource "aws_iam_openid_connect_provider" "vault" {
  count = local.trust_vault && !var.reuse_vault_oidc_provider ? 1 : 0

  url            = var.vault_issuer_url
  client_id_list = [var.vault_audience]
  tags           = var.tags
}

data "aws_iam_openid_connect_provider" "vault" {
  count = local.trust_vault && var.reuse_vault_oidc_provider ? 1 : 0

  url = var.vault_issuer_url

  lifecycle {
    postcondition {
      condition     = contains(self.client_id_list, var.vault_audience)
      error_message = "The existing OIDC provider for ${var.vault_issuer_url} does not list the audience ${var.vault_audience}. Add it to the provider, then run terraform apply again."
    }
  }
}

locals {
  oidc_provider_arn = one(concat(aws_iam_openid_connect_provider.vault[*].arn, data.aws_iam_openid_connect_provider.vault[*].arn))
}

module "role" {
  source = "./modules/role"
  count  = var.enable_s3 ? 1 : 0

  name                = var.role_name
  description         = var.enable_remediation ? "Ray Security access to S3, CloudTrail, AWS Config, Access Analyzer and IAM, with S3 remediation" : "Ray Security read-only access to S3, CloudTrail, AWS Config, Access Analyzer and IAM"
  trusted_account_arn = var.trusted_account_arn
  external_id         = var.external_id
  oidc_provider_arn   = local.oidc_provider_arn
  vault_issuer_url    = var.vault_issuer_url
  vault_audience      = var.vault_audience
  wiper_names         = var.wiper_names
  tags                = var.tags
}

module "s3_access" {
  source = "./modules/s3-access"
  count  = var.enable_s3 ? 1 : 0

  role_name                = module.role[0].name
  s3_bucket_names          = var.s3_bucket_names
  include_kms_permissions  = var.include_kms_permissions
  enable_remediation       = var.enable_remediation
  remediation_bucket_names = var.remediation_bucket_names
}

module "identity_center_role" {
  source = "./modules/role"
  count  = var.enable_identity_center ? 1 : 0

  name                = var.identity_center_role_name
  description         = "Ray Security read-only access to Identity Center, SSO Admin and Organizations"
  trusted_account_arn = var.trusted_account_arn
  external_id         = var.external_id
  oidc_provider_arn   = local.oidc_provider_arn
  vault_issuer_url    = var.vault_issuer_url
  vault_audience      = var.vault_audience
  wiper_names         = var.wiper_names
  tags                = var.tags
}

module "identity_center_access" {
  source = "./modules/identity-center-access"
  count  = var.enable_identity_center ? 1 : 0

  role_name = module.identity_center_role[0].name
}

module "access_analyzer" {
  source = "./modules/access-analyzer"
  count  = length(var.access_analyzer_regions) > 0 ? 1 : 0

  regions = var.access_analyzer_regions
  tags    = var.tags
}

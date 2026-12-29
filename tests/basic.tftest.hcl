provider "aws" {
  region                      = "us-east-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
}

variables {
  external_id = "T2testtenant000000000000000"
}

run "defaults_create_s3_role_only" {
  command = plan

  assert {
    condition     = length(module.role) == 1 && length(module.identity_center_role) == 0 && length(module.access_analyzer) == 0
    error_message = "defaults must create only the S3 role"
  }

  assert {
    condition     = jsondecode(module.role[0].assume_role_policy).Statement[0].Principal.AWS == "arn:aws:iam::992382604000:root"
    error_message = "trust policy must name the Ray AWS account"
  }

  assert {
    condition     = jsondecode(module.role[0].assume_role_policy).Statement[0].Action == "sts:AssumeRole"
    error_message = "trust policy must allow sts:AssumeRole only"
  }

  assert {
    condition     = jsondecode(module.role[0].assume_role_policy).Statement[0].Condition.StringEquals["sts:ExternalId"] == "T2testtenant000000000000000"
    error_message = "trust policy must require the tenant External ID"
  }
}

run "custom_trusted_principal" {
  command = plan

  variables {
    trusted_account_arn = "arn:aws:iam::891377348453:root"
  }

  assert {
    condition     = jsondecode(module.role[0].assume_role_policy).Statement[0].Principal.AWS == "arn:aws:iam::891377348453:root"
    error_message = "trusted_account_arn must replace the default principal"
  }
}

run "scoped_buckets" {
  command = plan

  variables {
    s3_bucket_names = ["data-bucket", "logs-bucket"]
  }

  assert {
    condition = contains(
      flatten([for s in jsondecode(module.s3_access[0].policy_json).Statement : s.Resource if s.Sid == "S3ObjectReadAccess"]),
      "arn:aws:s3:::logs-bucket/*"
    )
    error_message = "object access must cover every listed bucket"
  }

  assert {
    condition = !contains(
      flatten([for s in jsondecode(module.s3_access[0].policy_json).Statement : s.Resource if s.Sid == "S3ObjectReadAccess"]),
      "*"
    )
    error_message = "scoped buckets must not fall back to all buckets"
  }
}

run "read_only" {
  command = plan

  variables {
    enable_identity_center = true
  }

  assert {
    condition = alltrue([
      for action in flatten([for s in jsondecode(module.s3_access[0].policy_json).Statement : s.Action if startswith(s.Sid, "S3")]) :
      can(regex("^s3:(Get|List|Describe)", action))
    ])
    error_message = "S3 statements must be read-only"
  }

  assert {
    condition = alltrue([
      for action in flatten([for s in jsondecode(module.identity_center_access[0].policy_json).Statement : s.Action]) :
      can(regex(":(Get|List|Describe|IsMemberInGroups)", action))
    ])
    error_message = "Identity Center policy must be read-only"
  }
}

run "management_account" {
  command = plan

  variables {
    enable_s3              = false
    enable_identity_center = true
  }

  assert {
    condition     = length(module.role) == 0 && length(module.identity_center_role) == 1
    error_message = "management-account run must create only the Identity Center role"
  }

  assert {
    condition     = jsondecode(module.identity_center_role[0].assume_role_policy).Statement[0].Condition.StringEquals["sts:ExternalId"] == "T2testtenant000000000000000"
    error_message = "Identity Center trust must require the tenant External ID"
  }
}

run "access_analyzer_per_region" {
  command = plan

  variables {
    access_analyzer_regions = ["us-east-1", "eu-west-1"]
  }

  assert {
    condition     = length(module.access_analyzer[0].types) == 2
    error_message = "one analyzer per region"
  }

  assert {
    condition     = module.access_analyzer[0].types["eu-west-1"] == "ACCOUNT_INTERNAL_ACCESS"
    error_message = "analyzer must be the account-internal type wiper looks for"
  }
}

run "external_id_required" {
  command = plan

  variables {
    external_id = ""
  }

  expect_failures = [var.external_id]
}

run "account_id_must_be_12_digits" {
  command = plan

  variables {
    account_id = "12345"
  }

  expect_failures = [var.account_id]
}

run "no_account_check_by_default" {
  command = plan

  assert {
    condition     = length(data.aws_caller_identity.current) == 0
    error_message = "without account_id the module must not call STS"
  }
}

run "remediation_off_by_default" {
  command = plan

  assert {
    condition     = module.s3_access[0].remediation_policy_json == null
    error_message = "the role must stay read-only unless enable_remediation is set"
  }
}

run "remediation_scoped_to_its_own_bucket_list" {
  command = plan

  variables {
    enable_remediation       = true
    s3_bucket_names          = ["data-bucket", "logs-bucket"]
    remediation_bucket_names = ["data-bucket"]
  }

  assert {
    condition = {
      for s in jsondecode(module.s3_access[0].remediation_policy_json).Statement :
      s.Sid => { actions = toset(flatten([s.Action])), resources = toset(flatten([s.Resource])) }
      } == {
      S3BucketRemediation = {
        actions   = toset(["s3:GetBucketPolicy", "s3:GetBucketPublicAccessBlock", "s3:PutBucketPolicy", "s3:DeleteBucketPolicy", "s3:PutBucketPublicAccessBlock"])
        resources = toset(["arn:aws:s3:::data-bucket"])
      }
      S3ObjectTagging = {
        actions   = toset(["s3:GetObjectTagging", "s3:PutObjectTagging", "s3:DeleteObjectTagging"])
        resources = toset(["arn:aws:s3:::data-bucket/*"])
      }
    }
    error_message = "bucket writes must target remediation_bucket_names and tag writes their objects, nothing more"
  }
}

run "remediation_never_covers_every_bucket" {
  command = plan

  variables {
    enable_remediation       = true
    remediation_bucket_names = ["data-bucket"]
  }

  assert {
    condition = toset(flatten([
      for s in jsondecode(module.s3_access[0].remediation_policy_json).Statement : s.Resource
    ])) == toset(["arn:aws:s3:::data-bucket", "arn:aws:s3:::data-bucket/*"])
    error_message = "with every bucket readable, remediation must still cover only remediation_bucket_names"
  }
}

run "remediation_needs_its_bucket_list" {
  command = plan

  variables {
    enable_remediation = true
  }

  expect_failures = [var.remediation_bucket_names]
}

run "remediation_bucket_names_need_enable_remediation" {
  command = plan

  variables {
    remediation_bucket_names = ["data-bucket"]
  }

  expect_failures = [var.remediation_bucket_names]
}

run "remediation_refuses_an_empty_bucket_name" {
  command = plan

  variables {
    enable_remediation       = true
    remediation_bucket_names = [""]
  }

  expect_failures = [var.remediation_bucket_names]
}

run "remediation_module_needs_its_bucket_list" {
  command = plan

  module {
    source = "./modules/s3-access"
  }

  variables {
    role_name          = "RaySecurityRole"
    enable_remediation = true
  }

  expect_failures = [var.remediation_bucket_names]
}

run "remediation_module_refuses_a_bucket_path" {
  command = plan

  module {
    source = "./modules/s3-access"
  }

  variables {
    role_name                = "RaySecurityRole"
    enable_remediation       = true
    remediation_bucket_names = ["data-bucket/reports"]
  }

  expect_failures = [var.remediation_bucket_names]
}

run "remediation_refuses_a_bucket_list_over_the_iam_size_limit" {
  command = plan

  module {
    source = "./modules/s3-access"
  }

  variables {
    role_name                = "RaySecurityRole"
    enable_remediation       = true
    s3_bucket_names          = [for i in range(60) : "ray-security-scanned-bucket-${i}"]
    remediation_bucket_names = [for i in range(60) : "ray-security-scanned-bucket-${i}"]
  }

  expect_failures = [aws_iam_role_policy.remediation]
}

run "remediation_keeps_headroom_under_the_iam_size_limit" {
  command = plan

  module {
    source = "./modules/s3-access"
  }

  variables {
    role_name                = "RaySecurityRole"
    enable_remediation       = true
    s3_bucket_names          = [for i in range(39) : format("bucket-%023d", i)]
    remediation_bucket_names = [for i in range(39) : format("bucket-%023d", i)]
  }

  expect_failures = [aws_iam_role_policy.remediation]
}

run "no_vault_login_by_default" {
  command = plan

  assert {
    condition     = length(aws_iam_openid_connect_provider.vault) == 0 && length(data.aws_iam_openid_connect_provider.vault) == 0
    error_message = "without wiper_names the module must not create or read an OIDC provider"
  }

  assert {
    condition     = length(jsondecode(module.role[0].assume_role_policy).Statement) == 1
    error_message = "without wiper_names the trust policy must hold only the Ray AWS account"
  }
}

run "vault_only" {
  command = plan

  override_resource {
    target          = aws_iam_openid_connect_provider.vault
    override_during = plan
    values = {
      arn = "arn:aws:iam::123456789012:oidc-provider/oidc.raysecurity.io/v1/identity/oidc"
    }
  }

  variables {
    external_id            = null
    wiper_names            = ["wiper-a", "wiper-b"]
    enable_identity_center = true
  }

  assert {
    condition = jsondecode(module.role[0].assume_role_policy).Statement == [{
      Effect    = "Allow"
      Action    = ["sts:TagSession", "sts:AssumeRoleWithWebIdentity"]
      Principal = { Federated = "arn:aws:iam::123456789012:oidc-provider/oidc.raysecurity.io/v1/identity/oidc" }
      Condition = {
        StringEquals = {
          "oidc.raysecurity.io/v1/identity/oidc:aud" = "raysecurity-aws"
          "aws:RequestTag/wiper"                     = ["wiper-a", "wiper-b"]
        }
        "ForAllValues:StringEquals" = { "aws:TagKeys" = "wiper" }
      }
    }]
    error_message = "Vault-only trust must be exactly the web identity statement"
  }

  assert {
    condition     = module.identity_center_role[0].assume_role_policy == module.role[0].assume_role_policy
    error_message = "the Identity Center role must get the same trust"
  }

  assert {
    condition     = aws_iam_openid_connect_provider.vault[0].url == "https://oidc.raysecurity.io/v1/identity/oidc" && aws_iam_openid_connect_provider.vault[0].client_id_list == toset(["raysecurity-aws"])
    error_message = "the provider must use the issuer URL and audience"
  }
}

run "both_logins" {
  command = plan

  override_resource {
    target          = aws_iam_openid_connect_provider.vault
    override_during = plan
    values = {
      arn = "arn:aws:iam::123456789012:oidc-provider/issuer.example.com/v1/identity/oidc"
    }
  }

  variables {
    wiper_names      = ["wiper-a"]
    vault_issuer_url = "https://issuer.example.com/v1/identity/oidc"
  }

  assert {
    condition     = [for s in jsondecode(module.role[0].assume_role_policy).Statement : keys(s.Principal)[0]] == ["AWS", "Federated"]
    error_message = "the role must trust both the Ray AWS account and Vault"
  }

  assert {
    condition     = jsondecode(module.role[0].assume_role_policy).Statement[1].Condition.StringEquals["issuer.example.com/v1/identity/oidc:aud"] == "raysecurity-aws"
    error_message = "the audience condition key must follow vault_issuer_url"
  }
}

run "reuses_the_existing_provider" {
  command = plan

  override_data {
    target = data.aws_iam_openid_connect_provider.vault
    values = {
      arn            = "arn:aws:iam::123456789012:oidc-provider/oidc.raysecurity.io/v1/identity/oidc"
      client_id_list = ["raysecurity-aws"]
    }
  }

  variables {
    wiper_names               = ["wiper-a"]
    reuse_vault_oidc_provider = true
  }

  assert {
    condition     = length(aws_iam_openid_connect_provider.vault) == 0
    error_message = "reuse must not create a provider"
  }

  assert {
    condition     = jsondecode(module.role[0].assume_role_policy).Statement[1].Principal.Federated == "arn:aws:iam::123456789012:oidc-provider/oidc.raysecurity.io/v1/identity/oidc"
    error_message = "the role must trust the existing provider"
  }
}

run "reused_provider_needs_the_audience" {
  command = plan

  override_data {
    target = data.aws_iam_openid_connect_provider.vault
    values = {
      client_id_list = ["sts.amazonaws.com"]
    }
  }

  variables {
    wiper_names               = ["wiper-a"]
    reuse_vault_oidc_provider = true
  }

  expect_failures = [data.aws_iam_openid_connect_provider.vault]
}

run "trusting_nobody_fails" {
  command = plan

  variables {
    external_id = null
  }

  expect_failures = [var.external_id]
}

run "wiper_name_empty_refused" {
  command = plan

  variables {
    wiper_names = [""]
  }

  expect_failures = [var.wiper_names]
}

run "wiper_name_star_refused" {
  command = plan

  variables {
    wiper_names = ["wiper-*"]
  }

  expect_failures = [var.wiper_names]
}

run "wiper_name_question_mark_refused" {
  command = plan

  variables {
    wiper_names = ["wiper-?"]
  }

  expect_failures = [var.wiper_names]
}

run "wiper_name_probe_refused" {
  command = plan

  variables {
    wiper_names = ["__probe__"]
  }

  expect_failures = [var.wiper_names]
}

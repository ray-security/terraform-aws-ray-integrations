variable "external_id" {
  description = "External ID shown on the Ray Security S3 setup screen. When set, the Ray Security AWS account can assume the roles, and only when it presents it"
  type        = string
  default     = null

  validation {
    condition     = var.external_id == null ? true : length(var.external_id) >= 2 && length(var.external_id) <= 1224 && can(regex("^[\\w+=,.@:/-]+$", var.external_id))
    error_message = "external_id must be the External ID shown on the Ray Security S3 setup screen (2-1224 characters of letters, digits and _+=,.@:/-)."
  }

  validation {
    condition     = var.external_id != null || length(var.wiper_names) > 0
    error_message = "The roles would trust nobody: set external_id, wiper_names, or both."
  }
}

variable "wiper_names" {
  description = "Wiper names shown on the Ray Security setup screen. When set, the roles trust tokens that Ray Security's Vault signs for these wipers"
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for name in var.wiper_names : can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", name))])
    error_message = "wiper_names takes exact wiper names: 1-63 lowercase letters, digits and hyphens, no wildcards."
  }
}

variable "vault_issuer_url" {
  description = "Issuer URL of Ray Security's Vault. Change it only if the setup screen shows a different one"
  type        = string
  default     = "https://oidc.raysecurity.io/v1/identity/oidc"
  nullable    = false

  validation {
    condition     = startswith(var.vault_issuer_url, "https://") && !endswith(var.vault_issuer_url, "/")
    error_message = "vault_issuer_url must start with https:// and have no trailing slash."
  }
}

variable "vault_audience" {
  description = "Audience of the Vault tokens. Change it only if the setup screen shows a different one"
  type        = string
  default     = "raysecurity-aws"
  nullable    = false
}

variable "reuse_vault_oidc_provider" {
  description = "Use the OIDC provider for vault_issuer_url that this AWS account already has, instead of creating one"
  type        = bool
  default     = false
}

variable "account_id" {
  description = "12-digit ID of the AWS account this configuration is for. When set, plan fails before any change unless the AWS credentials belong to that account"
  type        = string
  default     = null

  validation {
    condition     = var.account_id == null || can(regex("^[0-9]{12}$", var.account_id))
    error_message = "account_id must be a 12-digit AWS account ID."
  }
}

variable "trusted_account_arn" {
  description = "AWS principal allowed to assume the roles. Used only with external_id. Change it only if the setup screen shows a different trusted principal"
  type        = string
  default     = "arn:aws:iam::992382604000:root"
}

variable "enable_s3" {
  description = "Create the role Ray Security uses to scan this account's S3 buckets and IAM"
  type        = bool
  default     = true
}

variable "role_name" {
  description = "Name of the S3 scanning role"
  type        = string
  default     = "RaySecurityRole"
}

variable "s3_bucket_names" {
  description = "Buckets Ray Security may read. Empty means all buckets. Include the bucket your CloudTrail and S3 access logs are written to"
  type        = list(string)
  default     = []
}

variable "include_kms_permissions" {
  description = "Allow decrypting SSE-KMS encrypted objects and log files"
  type        = bool
  default     = false
}

variable "enable_remediation" {
  description = "Let remediation actions run from Ray Security change bucket policies, Block Public Access and object tags on the buckets in remediation_bucket_names. Off keeps the role read-only"
  type        = bool
  default     = false

  validation {
    condition     = !var.enable_remediation || var.enable_s3
    error_message = "enable_remediation extends the S3 role, so it needs enable_s3 = true."
  }
}

variable "remediation_bucket_names" {
  description = "Buckets remediation actions may change, required with enable_remediation. Leave out the buckets your logs and Terraform state are written to"
  type        = list(string)
  default     = []

  validation {
    condition     = var.enable_remediation || length(var.remediation_bucket_names) == 0
    error_message = "remediation_bucket_names only applies with enable_remediation = true."
  }

  validation {
    condition     = !var.enable_remediation || length(var.remediation_bucket_names) > 0
    error_message = "enable_remediation needs remediation_bucket_names: list the buckets remediation actions may change."
  }

  validation {
    condition     = alltrue([for bucket in var.remediation_bucket_names : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", bucket))])
    error_message = "remediation_bucket_names takes plain S3 bucket names: 3-63 characters, lowercase letters, digits, dots and hyphens, no wildcards or paths."
  }
}

variable "enable_identity_center" {
  description = "Create the Identity Center role. Set true only in your AWS Organizations management account"
  type        = bool
  default     = false
}

variable "identity_center_role_name" {
  description = "Name of the Identity Center role"
  type        = string
  default     = "RaySecurityIdentityCenterRole"
}

variable "access_analyzer_regions" {
  description = "Regions to create an account-internal Access Analyzer in (AWS charges for it). Use the regions of your buckets. Empty creates none"
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Tags to apply to every resource"
  type        = map(string)
  default     = {}
}

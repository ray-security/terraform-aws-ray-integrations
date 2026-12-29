variable "name" {
  description = "Name of the IAM role"
  type        = string
}

variable "description" {
  description = "Description of the IAM role"
  type        = string
}

variable "trusted_account_arn" {
  description = "AWS principal allowed to assume the role (the Ray Security AWS account)"
  type        = string
}

variable "external_id" {
  description = "External ID the Ray Security AWS account must present to assume the role. Null means that account is not trusted"
  type        = string
  default     = null

  validation {
    condition     = var.external_id != null || length(var.wiper_names) > 0
    error_message = "The role would trust nobody: set external_id, wiper_names, or both."
  }
}

variable "wiper_names" {
  description = "Wiper names whose Vault tokens may assume the role. Empty means no Vault login"
  type        = list(string)
  default     = []
}

variable "oidc_provider_arn" {
  description = "ARN of the IAM OIDC provider for the Vault issuer; required with wiper_names"
  type        = string
  default     = null
}

variable "vault_issuer_url" {
  description = "Issuer URL of the Vault that signs the tokens; required with wiper_names"
  type        = string
  default     = null
}

variable "vault_audience" {
  description = "Audience of the Vault tokens; required with wiper_names"
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags to apply to the role"
  type        = map(string)
  default     = {}
}

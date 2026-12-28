resource "aws_iam_role" "this" {
  name               = var.name
  description        = var.description
  assume_role_policy = data.aws_iam_policy_document.trust.json

  tags = var.tags
}

data "aws_iam_policy_document" "trust" {
  dynamic "statement" {
    for_each = var.external_id[*]

    content {
      effect = "Allow"

      principals {
        type        = "AWS"
        identifiers = [var.trusted_account_arn]
      }

      actions = ["sts:AssumeRole"]

      condition {
        test     = "StringEquals"
        variable = "sts:ExternalId"
        values   = [statement.value]
      }
    }
  }

  dynamic "statement" {
    for_each = length(var.wiper_names) > 0 ? [trimprefix(var.vault_issuer_url, "https://")] : []

    content {
      effect = "Allow"

      principals {
        type        = "Federated"
        identifiers = [var.oidc_provider_arn]
      }

      actions = ["sts:AssumeRoleWithWebIdentity", "sts:TagSession"]

      condition {
        test     = "StringEquals"
        variable = "${statement.value}:aud"
        values   = [var.vault_audience]
      }

      condition {
        test     = "StringEquals"
        variable = "aws:RequestTag/wiper"
        values   = var.wiper_names
      }

      condition {
        test     = "ForAllValues:StringEquals"
        variable = "aws:TagKeys"
        values   = ["wiper"]
      }
    }
  }
}

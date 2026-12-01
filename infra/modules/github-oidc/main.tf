# GitHub Actions federation: the account's OIDC provider for token.actions.githubusercontent.com
# and the CI role that trusted workflows assume. No access key exists anywhere.
#
# The role can read only itself and the provider, so it can never widen its own trust or
# permissions. A change to either is made first in the console by the administrator, and the
# next plan must then show no change. See docs/github-oidc-runbook.md.

locals {
  github_oidc_host = "token.actions.githubusercontent.com"
  github_audience  = "sts.amazonaws.com"
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://${local.github_oidc_host}"
  client_id_list = [local.github_audience]

  # AWS validates GitHub tokens against its own trusted root CAs, so no thumbprint is pinned.

  lifecycle {
    # Destroying the provider cuts every GitHub Actions workflow off from AWS. To stop managing it,
    # use a `removed` block with `destroy = false` (see docs/github-oidc-runbook.md).
    prevent_destroy = true
  }
}

data "aws_iam_policy_document" "trust" {
  statement {
    sid     = "GitHubActionsStageEnvironment"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.github_oidc_host}:aud"
      values   = [local.github_audience]
    }

    # Exact match: no other repository, branch, pull request or environment.
    condition {
      test     = "StringEquals"
      variable = "${local.github_oidc_host}:sub"
      values   = [var.github_subject]
    }
  }
}

resource "aws_iam_role" "ci" {
  name                 = var.role_name
  description          = "GitHub Actions role for trusted workflows of the stage environment."
  assume_role_policy   = data.aws_iam_policy_document.trust.json
  max_session_duration = var.max_session_duration

  lifecycle {
    # CI cannot recreate the identity it runs as. See the provider above.
    prevent_destroy = true
  }
}

locals {
  state_bucket_arn = "arn:${data.aws_partition.current.partition}:s3:::${var.state_bucket_name}"
}

data "aws_iam_policy_document" "permissions" {
  # STS allows this call without a policy. It is listed so the identity check is explicit.
  statement {
    sid       = "ReadCallerIdentity"
    effect    = "Allow"
    actions   = ["sts:GetCallerIdentity"]
    resources = ["*"]
  }

  # Terraform state: list the bucket only at the state key, read and write the state object.
  # Terraform tolerates AccessDenied when it lists other workspaces under the default prefix.
  statement {
    sid       = "ListStateKey"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [local.state_bucket_arn]

    condition {
      test     = "StringEquals"
      variable = "s3:prefix"
      values   = [var.state_key]
    }
  }

  statement {
    sid       = "ReadWriteState"
    effect    = "Allow"
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = ["${local.state_bucket_arn}/${var.state_key}"]
  }

  # Native S3 lock file (`use_lockfile = true`).
  statement {
    sid       = "ManageStateLock"
    effect    = "Allow"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${local.state_bucket_arn}/${var.state_key}.tflock"]
  }

  # Read-only access to the federation itself, so Terraform can import and refresh it.
  # There is no write action: the role cannot change its own trust or permissions.
  statement {
    sid    = "ReadOwnFederation"
    effect = "Allow"
    actions = [
      "iam:GetRole",
      "iam:GetRolePolicy",
      "iam:ListRolePolicies",
      "iam:ListAttachedRolePolicies",
      "iam:ListRoleTags",
      "iam:GetOpenIDConnectProvider",
      "iam:ListOpenIDConnectProviderTags",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/${var.role_name}",
      aws_iam_openid_connect_provider.github.arn,
    ]
  }
}

resource "aws_iam_role_policy" "ci" {
  name   = var.role_name
  role   = aws_iam_role.ci.name
  policy = data.aws_iam_policy_document.permissions.json
}

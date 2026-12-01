# The administrator creates the OIDC provider and the CI role once in the console, because CI
# cannot create the identity it runs as. These blocks adopt them into this state on the first
# apply, which runs in CI through that role (see docs/github-oidc-runbook.md). Once adopted,
# they are no-ops and can be removed in a later change.

import {
  to = module.github_oidc.aws_iam_openid_connect_provider.github
  id = "arn:aws:iam::${var.allowed_account_id}:oidc-provider/token.actions.githubusercontent.com"
}

import {
  to = module.github_oidc.aws_iam_role.ci
  id = "stage-certlab-ci-deploy"
}

import {
  to = module.github_oidc.aws_iam_role_policy.ci
  id = "stage-certlab-ci-deploy:stage-certlab-ci-deploy"
}

# GitHub OIDC federation runbook

GitHub Actions reaches AWS through OpenID Connect. A trusted workflow exchanges a short-lived GitHub token for temporary credentials of one IAM role in `certlab-stage`. No AWS access key exists in GitHub, in the repository or anywhere else. The decision is in [ADR-0006](adr/0006-infrastructure-aws-terraform.md), and the conventions it applies are in [stage-bootstrap.md](stage-bootstrap.md#terraform-state-and-ci-identity).

The repository is public. This page uses placeholders such as `<account-id>` and `<state-bucket>`. Never replace them in the repository, in an issue or in a pull request.

## What exists

| Piece | Where | Purpose |
|---|---|---|
| OIDC provider `token.actions.githubusercontent.com` | `certlab-stage`, declared in `infra/modules/github-oidc` | Trusts tokens issued by GitHub Actions, audience `sts.amazonaws.com`. One per account. |
| IAM role `stage-certlab-ci-deploy` | `certlab-stage`, same module | The only identity CI uses. One-hour maximum session. |
| Inline policy `stage-certlab-ci-deploy` | On that role | The permission boundary described below. |
| GitHub Environment `stage` | Repository settings | Holds the role ARN, account ID, state bucket name and region. Deploys only from `main`. |
| `.github/workflows/aws-oidc-smoke.yml` | Repository | Manual smoke test: assumes the role with a session policy that allows only `sts:GetCallerIdentity`, and checks the caller identity. |
| `.github/workflows/stage-terraform.yml` | Repository | Manual `plan` of `infra/envs/stage`, and `apply` of that same plan when asked. |

## Trust

The trust policy allows `sts:AssumeRoleWithWebIdentity` only when both conditions hold, with `StringEquals` and no wildcard:

- `token.actions.githubusercontent.com:aud` is `sts.amazonaws.com`;
- `token.actions.githubusercontent.com:sub` is `repo:jlucasgaspar@40281568/certlab@1473495363:environment:stage`.

The repository uses GitHub's immutable subject format (`use_immutable_subject` in the repository OIDC settings). The subject carries the numeric IDs of the owner (`40281568`) and of the repository (`1473495363`) next to their names. If the account or the repository is deleted and someone recreates one with the same name, the IDs differ and its tokens do not match. The IDs are public in the GitHub API and are not private identifiers. Check the format with `gh api repos/jlucasgaspar/certlab/actions/oidc/customization/sub`.

GitHub sets that subject only for a job that declares `environment: stage` in this repository. The environment accepts deployments only from `main`, so only reviewed code that went through a pull request can obtain the token. Every other context has a different subject and is denied by the trust policy:

| Context | `sub` claim | Result |
|---|---|---|
| Job with `environment: stage` on `main` | `repo:jlucasgaspar@40281568/certlab@1473495363:environment:stage` | Allowed |
| Job with `environment: stage` on another branch | Never issued: the environment rejects the branch before the job starts | Blocked by GitHub |
| Pull request job (including forks) | `repo:jlucasgaspar@40281568/certlab@1473495363:pull_request` | Denied by the trust policy |
| Push to a branch without an environment | `repo:jlucasgaspar@40281568/certlab@1473495363:ref:refs/heads/<branch>` | Denied by the trust policy |
| Another repository, a fork's own workflows, or a recreated account or repository with the same name | `repo:<other-owner>@<other-id>/<other-repo>@<other-id>:...` | Denied by the trust policy |

Pull request workflows also never request `id-token: write`, never declare `environment: stage` and never read the environment secrets. `ci.yml` keeps `contents: read`. No workflow uses `pull_request_target` with AWS.

The module rejects a subject that is not `repo:<owner>@<owner-id>/<repo>@<repo-id>:environment:<name>`, so neither a wildcard nor the mutable name-only format can be introduced by mistake.

## Permission boundary

The inline policy grants only what Terraform needs to run `infra/envs/stage` today:

- `sts:GetCallerIdentity`. STS allows it without a policy; it is listed to make the check explicit.
- `s3:ListBucket` on the state bucket, only with `s3:prefix` equal to `envs/stage/terraform.tfstate`.
- `s3:GetObject` and `s3:PutObject` on `envs/stage/terraform.tfstate`.
- `s3:GetObject`, `s3:PutObject` and `s3:DeleteObject` on `envs/stage/terraform.tfstate.tflock`, the native lock file.
- Read-only IAM actions on the role itself and on the OIDC provider (`iam:GetRole`, `iam:GetRolePolicy`, `iam:ListRolePolicies`, `iam:ListAttachedRolePolicies`, `iam:ListRoleTags`, `iam:GetOpenIDConnectProvider`, `iam:ListOpenIDConnectProviderTags`), so Terraform can import and refresh them.

It grants nothing else: no access to the bootstrap state, no IAM write, and no Lambda, API Gateway, CloudWatch, CloudFront, application bucket, Route 53, ACM or SSM permission.

**The role cannot change its own trust or permissions.** It has no IAM write action. A role that could rewrite its own policy could grant itself administrator access from any workflow that reaches it. So every change to the trust policy, the inline policy, the tags or the provider follows this order:

1. A pull request changes `infra/modules/github-oidc`. Its description lists the new actions and resources and why the issue needs them.
2. After the review, and before the CI apply, the administrator applies the same document in the console with `CertlabAdministrator` (see [Console creation](#console-creation-administrator-once)).
3. The `Stage Terraform` workflow plans with no change for the federation resources, then applies the rest.

A plan that wants to update the role, its policy or the provider means the console and the code differ. Do not apply it. Fix the console or the code first.

### Expanding the permissions

Each issue that introduces an AWS resource also widens this policy, in the same pull request, with only the actions and resource ARNs that resource needs. Rules:

- Name exact resource ARNs or name prefixes such as `stage-certlab-*`. `"Resource": "*"` needs a written justification in the pull request, for actions that do not support resource-level permissions.
- Use one statement per purpose, with a `Sid` that names it.
- When CI must create IAM roles for workloads (for example a Lambda execution role), the issue that needs it decides how to bound it, for example a permissions boundary that every created role must carry, and `iam:PassRole` limited to those roles. Until that decision exists, CI creates no IAM role.
- Production gets its own role and its own decision in phase 3. This role never reaches `certlab-prod`.

## Private values in GitHub

All of them live in the `stage` environment, never at repository level and never in the repository.

| Name | Type | Content |
|---|---|---|
| `AWS_ROLE_ARN` | Environment secret | ARN of `stage-certlab-ci-deploy`. |
| `AWS_ACCOUNT_ID` | Environment secret | The `certlab-stage` account ID. Being a secret, GitHub masks it in every log line, including inside ARNs printed by Terraform. |
| `TF_STATE_BUCKET` | Environment secret | Name of the state bucket (`stage-certlab-tfstate-` plus the private suffix). |
| `AWS_REGION` | Environment variable | `us-east-1`. Not private. |

The workflows also set `mask-aws-account-id`, never print the caller identity, and keep the Terraform plan file on the runner. Terraform marks the bucket name and the role ARN as sensitive.

## Console creation (administrator, once)

CI cannot create the identity it runs as, so the administrator creates the provider and the role once in the console with `CertlabAdministrator` on `certlab-stage`, as `admin` (the exception in [stage-bootstrap.md](stage-bootstrap.md#human-access-and-root)). No CLI profile is used. Terraform then adopts both through `import` blocks in `infra/envs/stage/imports.tf`.

Every value must match the Terraform code exactly, because the role cannot correct a difference later.

1. **IAM → Identity providers → Add provider.** Type OpenID Connect, provider URL `https://token.actions.githubusercontent.com`, audience `sts.amazonaws.com`. Add the four tags below. If a provider for that URL already exists, do not create a second one: check its audience and tags and fix them in place.
2. **IAM → Roles → Create role → Custom trust policy.** Paste the trust policy below with the real account ID. Skip the permission step. Name `stage-certlab-ci-deploy`, description `GitHub Actions role for trusted workflows of the stage environment.`, path `/`, maximum session duration 1 hour. Add the four tags below.
3. **The role → Add permissions → Create inline policy → JSON.** Paste the permission policy below with the real account ID and bucket name. Name it `stage-certlab-ci-deploy`.

Tags on the provider and the role (the provider `default_tags`):

| Key | Value |
|---|---|
| `project` | `certlab` |
| `environment` | `stage` |
| `managed-by` | `terraform` |
| `owner` | `certlab-maintainer` |

Trust policy:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "GitHubActionsStageEnvironment",
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::<account-id>:oidc-provider/token.actions.githubusercontent.com"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
          "token.actions.githubusercontent.com:sub": "repo:jlucasgaspar@40281568/certlab@1473495363:environment:stage"
        }
      }
    }
  ]
}
```

Permission policy:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "ReadCallerIdentity",
      "Effect": "Allow",
      "Action": "sts:GetCallerIdentity",
      "Resource": "*"
    },
    {
      "Sid": "ListStateKey",
      "Effect": "Allow",
      "Action": "s3:ListBucket",
      "Resource": "arn:aws:s3:::<state-bucket>",
      "Condition": {
        "StringEquals": {
          "s3:prefix": "envs/stage/terraform.tfstate"
        }
      }
    },
    {
      "Sid": "ReadWriteState",
      "Effect": "Allow",
      "Action": ["s3:GetObject", "s3:PutObject"],
      "Resource": "arn:aws:s3:::<state-bucket>/envs/stage/terraform.tfstate"
    },
    {
      "Sid": "ManageStateLock",
      "Effect": "Allow",
      "Action": ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"],
      "Resource": "arn:aws:s3:::<state-bucket>/envs/stage/terraform.tfstate.tflock"
    },
    {
      "Sid": "ReadOwnFederation",
      "Effect": "Allow",
      "Action": [
        "iam:GetRole",
        "iam:GetRolePolicy",
        "iam:ListRolePolicies",
        "iam:ListAttachedRolePolicies",
        "iam:ListRoleTags",
        "iam:GetOpenIDConnectProvider",
        "iam:ListOpenIDConnectProviderTags"
      ],
      "Resource": [
        "arn:aws:iam::<account-id>:role/stage-certlab-ci-deploy",
        "arn:aws:iam::<account-id>:oidc-provider/token.actions.githubusercontent.com"
      ]
    }
  ]
}
```

Attach no managed policy to the role. Until the adoption below has run, these pieces are unmanaged.

## GitHub configuration (maintainer, once)

1. **Settings → Environments → New environment** `stage`. Under **Deployment branches and tags**, choose **Selected branches and tags** and add only `main`. Do not allow administrators to bypass the protection rules.
2. In the environment, add the secrets `AWS_ROLE_ARN`, `AWS_ACCOUNT_ID` and `TF_STATE_BUCKET`, and the variable `AWS_REGION` = `us-east-1`. Paste values at the prompt (for example `gh secret set AWS_ROLE_ARN --env stage`) so they stay out of shell history.
3. **Settings → Actions → General → Allow specified actions**: add `aws-actions/configure-aws-credentials@*`. SHA pinning stays enforced.
4. Confirm there is no `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` or similar secret or variable at repository or environment level: `gh secret list`, `gh secret list --env stage`, `gh variable list` and `gh variable list --env stage` print names only.

## Adoption and smoke test (maintainer)

Run these from the **Actions** tab, on `main`, after the pull request that adds the workflows is merged.

1. Run **AWS OIDC smoke test**. It must end with `OIDC smoke test passed: stage-certlab-ci-deploy/github-<run-id>-<attempt>`.
2. Run **Stage Terraform** with `apply` unchecked. Read the plan. It must show exactly three imports (the provider, the role and its inline policy) and `0 to add, 0 to change, 0 to destroy`. Any change means the console differs from the code: fix it and plan again.
3. Run **Stage Terraform** with `apply` checked. Its plan must match the one reviewed in step 2, and the apply writes the three resources into the stage state.
4. Run **Stage Terraform** with `apply` unchecked again. It must report no changes and no imports.
5. Record in the issue only the date, the run status and that the plan matched. Never paste a log that shows an unmasked identifier.

An agent then verifies read-only with `certlab-stage-read`: the provider and its audience, the role trust policy, the inline policy, the absence of attached managed policies, the session duration and the tags. Agents never run the workflows.

## Negative check

A safe negative test would need a token for another context, which only another workflow can request. Instead, the check is deterministic: read the trust policy (`aws iam get-role --role-name stage-certlab-ci-deploy --query Role.AssumeRolePolicyDocument`) and confirm it has exactly one statement, the action `sts:AssumeRoleWithWebIdentity`, the provider as the only principal, and `StringEquals` on `aud` and `sub` with the values above. With `StringEquals`, any subject in the table above other than the environment one is denied. Confirm also that the `stage` environment allows only `main`.

## Rollback and removal

The provider and the role carry `prevent_destroy`. While their configuration exists, a plan that would destroy them fails, for example after a rename that forces replacement.

The protection lives in the configuration, so it does not cover removing it. If the module call or one of the resources is deleted from the code, for example by reverting this module, Terraform drops the `prevent_destroy` rule with it and plans to destroy what is still in the state. The CI role cannot execute that plan, because it has no IAM write action, so the apply fails with `AccessDenied`. A more privileged identity could execute it. Review every plan that destroys a federation resource and do not apply it: use the `removed` block below instead.

To stop managing them without deleting them:

1. Check that nothing else reads the `ci_role_arn` output (`git grep ci_role_arn`), then delete it from `infra/envs/stage/outputs.tf`. It references `module.github_oidc`, and Terraform cannot plan while it points to a module that no longer exists.
2. Delete `infra/envs/stage/imports.tf`.
3. Replace the module call in `infra/envs/stage/main.tf` with this block:

```hcl
removed {
  from = module.github_oidc

  lifecycle {
    destroy = false
  }
}
```

The next `Stage Terraform` apply then drops them from the state and leaves them in AWS. Deleting them for real is a separate decision: the administrator removes them in the console, and every workflow loses AWS access.

## Phase 1.3 deploy contract

The `Stage Terraform` workflow is the start of the stage pipeline. Phase 1.3 extends it under these rules:

- **Pull requests** run only the checks in [ci.md](ci.md), including `scripts/validate-terraform.sh`, with no AWS credentials and no `environment: stage`.
- **After a merge to `main`** one workflow, in the `stage` environment, runs in order: build, OIDC role assumption, `terraform plan -out=tfplan`, `terraform apply tfplan` (the same saved plan, never a fresh apply), then a smoke test of the deployed stage.
- **Mutual exclusion.** Every workflow that writes stage state uses the concurrency group `stage-terraform` with `cancel-in-progress: false`, so applies never overlap and none is cancelled midway. The native S3 lock file is the second barrier.
- The plan file stays on the runner. It is never uploaded as an artifact, because it can hold sensitive values.
- Destroying resources, importing manual resources and widening the CI role follow their own issue, with the plan reviewed first.

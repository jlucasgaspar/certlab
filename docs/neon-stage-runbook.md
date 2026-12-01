# Neon stage runbook

This runbook is the manual procedure that creates the stage PostgreSQL project on Neon and proves connectivity (roadmap phase 1.2, LAB-24). It applies the decisions in [stage-bootstrap.md](stage-bootstrap.md) and must not choose alternatives. A change to a decision is recorded there first.

The repository is public. This page contains no connection strings, hosts, project, branch or endpoint IDs, user names, passwords or account e-mail addresses. Keep those in the maintainer's password manager. See [Private identifiers](stage-bootstrap.md#private-identifiers).

## Responsibilities

- The **maintainer** runs every step that creates or changes a Neon resource, in the console. Agents never do.
- **Agents** prepare this runbook, guide the maintainer, and review sanitized evidence. They never receive or store a connection string.
- Nothing here is managed by Terraform. See [Decisions](#decisions).

## Approved parameters

These values come from [stage-bootstrap.md](stage-bootstrap.md#region-and-database-parameters).

| Parameter           | Value                                                                    |
| ------------------- | ------------------------------------------------------------------------ |
| Plan                | Free                                                                     |
| Projects            | Exactly one, dedicated to the Certlab stage environment                  |
| Cloud and region    | AWS `aws-us-east-1`                                                      |
| PostgreSQL major    | 18                                                                       |
| Enabled services    | PostgreSQL only                                                          |
| Compute             | Smallest size the plan allows, with scale to zero (idle suspension) on   |
| Extra branches      | None. Only the default branch exists                                     |
| Runtime connection  | Pooled endpoint, used by Lambda from phase 1.4                           |
| Migration connection | Direct endpoint, used by migrations and operations that need a session  |

## Prerequisites

- LAB-20 is done and [stage-bootstrap.md](stage-bootstrap.md) is merged.
- A password manager entry exists for the Neon account and for the connection strings. Neon sits outside AWS, so the account does not depend on the AWS Organization.
- A client that speaks PostgreSQL over TLS is available, for example `psql` 18 or later.

## Steps

After each step, record only "done" and the date in the pull request or issue, never an identifier.

### 1. Create the project

1. Create a Neon project dedicated to the Certlab stage environment, on the Free plan.
2. Choose the AWS cloud and the `aws-us-east-1` region, and PostgreSQL 18. Do not accept another default.
3. Keep the default branch, the default database and the owner role the console creates. Note their names in the password manager.

### 2. Disable what is out of scope

1. Leave Neon Auth, the Data API, Functions, Object Storage and AI Gateway off.
2. Do not add a paid plan, add-on, read replica or extra branch.
3. Do not enable proprietary extensions. Stay on plain PostgreSQL ([PostgreSQL compatibility](stage-bootstrap.md#postgresql-compatibility)).

### 3. Configure compute

1. Set the compute to the smallest size the Free plan allows.
2. Keep scale to zero (suspend when idle) on.
3. Read the Neon update policy for the project (compute and Postgres minor updates). Record the policy name, not an ID.

### 4. Store the connections

1. Copy the **direct** and the **pooled** connection strings to the password manager. The pooled host differs from the direct host in the console.
2. Label them: pooled for runtime, direct for migrations and operations that need a continuous session.
3. Do not paste either string into chat, an issue, a pull request, a log or a screenshot.

The password manager is the durable copy. A local `.env` file at the repository root is an optional convenience, and a weaker one: it is plaintext on disk and holds the stage owner credentials, which can do anything in the database.

- Keep in it only the connection the current task needs. Prefer the pooled one; add the direct one only while running migrations, and remove it afterwards. Leave it empty until a local consumer exists (phase 1.4).
- It is git-ignored (only `.env.example`, with empty values, is versioned) and must never be committed, copied to GitHub secrets or shared.
- A local deny rule for the agent client (for example `Read(./.env)` in the ignored `.claude/settings.local.json`) is one mitigation layer, not isolation. It covers the built-in file tools and recognized shell file commands such as `cat` or `head`. It does not block indirect reads, such as `grep -r` run from the directory that holds the file or a script that opens the file itself, and other processes with workspace access can still read it. Enforcing the restriction for shell commands needs the agent client's OS-level sandbox with filesystem read restrictions (see the client's sandbox settings). Do not rely on the deny rule alone.
- Phase 1.4 replaces these credentials with least-privilege roles, and the URLs move to SSM `SecureString`. Rotate the owner password then, or sooner if the file may have been exposed.

These initial credentials belong to the owner role. They are replaced by least-privilege roles in phase 1.4.

## Verification

The maintainer runs the checks from their own machine, once with each connection string, with TLS required (`sslmode=require` or stronger). The queries are read-only and create no schema or data.

```sql
SELECT current_database(), current_user, version();
SHOW server_version_num;
```

Then run `\conninfo` in the same `psql` session. It reports the TLS protocol and cipher of the client connection. Do not use `pg_stat_ssl` for this check: Neon terminates client TLS at its proxy, so that view describes only the proxy-to-backend hop.

Expected results, for each of the pooled and the direct connection:

- `version()` reports PostgreSQL 18.
- `\conninfo` reports an SSL protocol and cipher for the client connection.
- The database and role are the ones noted in step 1.

Then review in the Neon console: plan, region, PostgreSQL major, enabled services, compute size and scale to zero.

### Evidence to record

Put only this in the pull request or issue, with no host, ID, user or password:

| Check                                          | Result |
| ---------------------------------------------- | ------ |
| Plan is Free, one project                      |        |
| Region and cloud are `aws-us-east-1`           |        |
| PostgreSQL major is 18                         |        |
| Only PostgreSQL is enabled                     |        |
| Compute is minimal with scale to zero          |        |
| Pooled connection: TLS on, PostgreSQL 18       |        |
| Direct connection: TLS on, PostgreSQL 18       |        |
| Credentials stored in the private store        |        |

Do not take screenshots of connection dialogs. If a screenshot is useful, crop out every identifier.

## Recorded evidence

Verified by the maintainer on 2026-11-30. No host, ID, user or password is recorded.

| Check                                    | Result                                                                  |
| ---------------------------------------- | ----------------------------------------------------------------------- |
| Plan and projects                        | Free plan, one project dedicated to stage                               |
| Cloud and region                         | AWS `aws-us-east-1`                                                     |
| PostgreSQL major                         | 18 (server 18.7), see [the decision](stage-bootstrap.md#region-and-database-parameters) |
| Default branch                           | One branch, the default, named `stage` (renamed from `production` on 2026-12-01); no extra branches |
| Database and owner role                  | Default database and owner role; the owner is not a superuser           |
| Enabled services                         | PostgreSQL only; Data API off, Better Auth, Object storage, Functions and AI Gateway not provisioned |
| Compute                                  | 0.25 to 2 CU, the Free plan range; scale to zero after 5 minutes idle   |
| Pooled connection                        | Server 18.7; client TLS 1.3, `TLS_AES_256_GCM_SHA384`                   |
| Direct connection                        | Server 18.7; client TLS 1.3, `TLS_AES_256_GCM_SHA384`                   |
| Credentials                              | Direct and pooled strings in the maintainer's private store             |
| After the branch rename (2026-12-01)     | The default branch is `stage`, the only one. Pooled and direct connections both work: server 18.7, client TLS 1.3, `TLS_AES_256_GCM_SHA384`; same database and owner role as before |
| Mutations by agents                      | None                                                                    |

The default branch was created as `production` because the Neon console proposed it, and was renamed to `stage` on 2026-12-01 so the name matches the environment. It is the stage database and the production environment is a separate Phase 3 resource. The rename kept the same branch, so data and size are unchanged.

## Handoff to phase 1.4

Phase 1.4 defines schema, roles and consumers. Until then this project only has the owner role and no schema.

- Create two roles: `certlab_app` for the runtime and `certlab_migrator` for migrations. Define grants from the access patterns of phase 1.4.
- Store each connection URL in SSM Parameter Store as a `SecureString`:
  - `/certlab/stage/database/runtime-url`: pooled URL of `certlab_app`.
  - `/certlab/stage/database/migration-url`: direct URL of `certlab_migrator`.
- The stage Lambda reads only `runtime-url`. The migration workflow, authenticated by OIDC, reads only `migration-url`. Give each its own IAM permission.
- Do not copy these URLs to GitHub secrets.
- Replace the initial owner credentials once the roles exist and are verified.
- If Terraform ever provisions these values, use Terraform 1.11 or later with `value_wo` fed by an ephemeral input ([Neon and secrets](stage-bootstrap.md#neon-and-secrets)).

## Decisions

| Decision                                       | Reason                                                                                                  | Review when                                                                                                          |
| ---------------------------------------------- | ------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| Create the project in the console, not in Terraform | The `neondatabase/neon` provider is beta and needs an extra `NEON_API_KEY`. One long-lived project does not justify that risk | The provider is stable, or Certlab needs more than one Neon project, or preview branches are approved |
| Use SSM `SecureString`, not Secrets Manager, in stage | Stage needs no automatic rotation or cross-account access, and Secrets Manager adds cost             | Automatic rotation, production controls or cross-account access are required                                        |

## Inventory

This entry is mirrored in the external services inventory in [repository-security.md](repository-security.md#external-services-inventory).

## Periodic review

Review the plan, enabled services and the owner credentials before each roadmap phase wrap-up, and when phase 1.4 replaces the initial credentials.

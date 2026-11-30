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
| PostgreSQL major    | 17                                                                       |
| Enabled services    | PostgreSQL only                                                          |
| Compute             | Smallest size the plan allows, with scale to zero (idle suspension) on   |
| Extra branches      | None. Only the default branch exists                                     |
| Runtime connection  | Pooled endpoint, used by Lambda from phase 1.4                           |
| Migration connection | Direct endpoint, used by migrations and operations that need a session  |

## Prerequisites

- LAB-20 is done and [stage-bootstrap.md](stage-bootstrap.md) is merged.
- A password manager entry exists for the Neon account and for the connection strings. Neon sits outside AWS, so the account does not depend on the AWS Organization.
- A client that speaks PostgreSQL over TLS is available, for example `psql` 17 or later.

## Steps

After each step, record only "done" and the date in the pull request or issue, never an identifier.

### 1. Create the project

1. Create a Neon project dedicated to the Certlab stage environment, on the Free plan.
2. Choose the AWS cloud and the `aws-us-east-1` region, and PostgreSQL 17. Do not accept another default.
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

The password manager is the durable copy. For local work the maintainer may also keep the two values in a `.env` file at the repository root. It is git-ignored (only `.env.example`, with empty values, is versioned), never committed, and not read by agents. Enforce that with a local deny rule for the agent client (for example `Read(./.env)` in the ignored `.claude/settings.local.json`), since an instruction alone does not stop a process with workspace read access. Do not copy it to GitHub secrets or share it.

These initial credentials belong to the owner role. They are replaced by least-privilege roles in phase 1.4.

## Verification

The maintainer runs the checks from their own machine, once with each connection string, with TLS required (`sslmode=require` or stronger). The queries are read-only and create no schema or data.

```sql
SELECT current_database(), current_user, version();
SHOW server_version_num;
```

Then run `\conninfo` in the same `psql` session. It reports the TLS protocol and cipher of the client connection. Do not use `pg_stat_ssl` for this check: Neon terminates client TLS at its proxy, so that view describes only the proxy-to-backend hop.

Expected results, for each of the pooled and the direct connection:

- `version()` reports PostgreSQL 17.
- `\conninfo` reports an SSL protocol and cipher for the client connection.
- The database and role are the ones noted in step 1.

Then review in the Neon console: plan, region, PostgreSQL major, enabled services, compute size and scale to zero.

### Evidence to record

Put only this in the pull request or issue, with no host, ID, user or password:

| Check                                          | Result |
| ---------------------------------------------- | ------ |
| Plan is Free, one project                      |        |
| Region and cloud are `aws-us-east-1`           |        |
| PostgreSQL major is 17                         |        |
| Only PostgreSQL is enabled                     |        |
| Compute is minimal with scale to zero          |        |
| Pooled connection: TLS on, PostgreSQL 17       |        |
| Direct connection: TLS on, PostgreSQL 17       |        |
| Credentials stored in the private store        |        |

Do not take screenshots of connection dialogs. If a screenshot is useful, crop out every identifier.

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

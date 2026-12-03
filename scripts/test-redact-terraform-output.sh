#!/usr/bin/env bash
# Offline test of the redaction scripts with realistic Terraform output and a fake `aws` command.
# The id below is fake. No credentials or network are used.

set -euo pipefail

cd "$(dirname "$0")/.."

workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT

id="abc123def4"

fail() {
  printf 'FAIL: %s\n' "$1" >&2
  exit 1
}

assert_no_id() {
  if grep -Fq -- "$id" <<<"$1"; then fail "$2: the id is still in the output"; fi
}

# 1. A first apply that succeeds.
first_apply="$(cat <<SAMPLE
aws_cloudwatch_log_group.api: Creating...
aws_cloudwatch_log_group.api: Creation complete after 0s [id=/aws/lambda/stage-certlab-api]
aws_lambda_function.api: Creating...
aws_lambda_function.api: Creation complete after 14s [id=stage-certlab-api]
aws_apigatewayv2_api.api: Creating...
aws_apigatewayv2_api.api: Creation complete after 1s [id=$id]
aws_apigatewayv2_integration.api: Creating...
aws_apigatewayv2_stage.default: Creating...
aws_lambda_permission.api_gateway_health: Creating...
aws_apigatewayv2_integration.api: Creation complete after 1s [id=k1m2n3o]
aws_apigatewayv2_route.health: Creating...
aws_apigatewayv2_stage.default: Creation complete after 2s [id=\$default]
aws_apigatewayv2_route.health: Creation complete after 1s [id=p4q5r6s]
aws_lambda_permission.api_gateway_health: Creation complete after 1s [id=AllowHttpApiGetHealth]

Apply complete! Resources: 7 added, 0 changed, 0 destroyed.

Outputs:

api_url = <sensitive>
SAMPLE
)"
out="$(printf '%s\n' "$first_apply" | scripts/redact-terraform-output.sh)"
assert_no_id "$out" 'first apply'
grep -Fq 'aws_apigatewayv2_api.api: Creation complete after 1s [id=***]' <<<"$out" || fail 'first apply: id line not redacted as expected'
grep -Fq 'aws_apigatewayv2_integration.api: Creation complete after 1s [id=k1m2n3o]' <<<"$out" || fail 'first apply: other ids must stay'
grep -Fq 'Apply complete! Resources: 7 added, 0 changed, 0 destroyed.' <<<"$out" || fail 'first apply: summary changed'
[[ "$(wc -l <<<"$out")" -eq "$(wc -l <<<"$first_apply")" ]] || fail 'first apply: the line count changed'

# 2. An apply that fails after the API was created, with the id in an error message.
failed_apply="$(cat <<SAMPLE
aws_apigatewayv2_api.api: Creation complete after 1s [id=$id]
aws_apigatewayv2_stage.default: Creating...
aws_lambda_permission.api_gateway_health: Creating...
╷
│ Error: creating API Gateway v2 Stage: operation error ApiGatewayV2: CreateStage, https response error StatusCode: 403, RequestID: 11111111-2222-3333-4444-555555555555, api error AccessDeniedException: User is not authorized to perform: apigateway:POST on resource: arn:aws:apigateway:us-east-1::/apis/$id/stages
│ 
│   with aws_apigatewayv2_stage.default,
│   on api.tf line 137, in resource "aws_apigatewayv2_stage" "default":
│  137: resource "aws_apigatewayv2_stage" "default" {
│ 
╵
╷
│ Error: adding Lambda Permission (stage-certlab-api/AllowHttpApiGetHealth): AccessDeniedException for arn:aws:execute-api:us-east-1:111111111111:$id/*/GET/health
╵
SAMPLE
)"
out="$(printf '%s\n' "$failed_apply" | scripts/redact-terraform-output.sh)"
assert_no_id "$out" 'failed apply'
grep -Fq '/apis/***/stages' <<<"$out" || fail 'failed apply: the API path was not redacted'
grep -Fq 'arn:aws:execute-api:us-east-1:111111111111:***/*/GET/health' <<<"$out" || fail 'failed apply: the execute-api ARN was not redacted as expected'
grep -Fq 'AccessDeniedException' <<<"$out" || fail 'failed apply: the error text changed'

# 3. A later refresh-only or no-change plan, and a plan that updates resources and shows api_id,
#    the invoke URL, a host name and the permission source ARN.
later_plan="$(cat <<SAMPLE
aws_apigatewayv2_api.api: Refreshing state... [id=$id]
aws_apigatewayv2_route.health: Refreshing state... [id=p4q5r6s]
aws_lambda_permission.api_gateway_health: Refreshing state... [id=AllowHttpApiGetHealth]

Terraform will perform the following actions:

  # aws_apigatewayv2_stage.default will be updated in-place
  ~ resource "aws_apigatewayv2_stage" "default" {
      ~ auto_deploy = true -> false
        api_id      = "$id"
        invoke_url  = "https://$id.execute-api.us-east-1.amazonaws.com/"
        id          = "\$default"
    }

  # aws_lambda_permission.api_gateway_health must be replaced
  ~ source_arn = "arn:aws:execute-api:us-east-1:111111111111:$id/*/GET/health" -> (known after apply)
SAMPLE
)"
out="$(printf '%s\n' "$later_plan" | scripts/redact-terraform-output.sh)"
assert_no_id "$out" 'later plan'
grep -Fq 'auto_deploy = true -> false' <<<"$out" || fail 'later plan: the diff changed'
grep -Fq 'api_id = "***"' <<<"$out" || fail 'later plan: api_id was not redacted'
grep -Fq 'https://***.execute-api.us-east-1.amazonaws.com/' <<<"$out" || fail 'later plan: the host was not redacted'

# 3b. A provider error quotes the id before any [id=...] line, and a replacement diff shows two api_id
#     values (the old and the new one).
early_error="$(cat <<SAMPLE
│ Error: reading API Gateway v2 API ($id): operation error ApiGatewayV2: GetApi, https response error StatusCode: 403, RequestID: 11111111-2222-3333-4444-555555555555, api error AccessDeniedException
│ Error: reading API Gateway v2 Stage ($id/\$default): operation error ApiGatewayV2: GetStage, https response error StatusCode: 403
│ Error: reading API Gateway v2 Route (p4q5r6s): later line that repeats $id in a log
SAMPLE
)"
out="$(printf '%s\n' "$early_error" | scripts/redact-terraform-output.sh)"
assert_no_id "$out" 'early error'
grep -Fq 'reading API Gateway v2 API (***): operation error' <<<"$out" || fail 'early error: the API line was not redacted as expected'
grep -Fq 'AccessDeniedException' <<<"$out" || fail 'early error: the error text changed'

replace_diff="$(cat <<SAMPLE
  ~ api_id      = "$id" -> "zzz999yyy8" # forces replacement
  ~ api_id = "zzz999yyy8" -> "$id"
SAMPLE
)"
out="$(printf '%s\n' "$replace_diff" | scripts/redact-terraform-output.sh)"
assert_no_id "$out" 'replacement diff'
grep -Fq 'zzz999yyy8' <<<"$out" && fail 'replacement diff: the new value was not redacted'
[[ "$(grep -c 'api_id = "\*\*\*" -> "\*\*\*"' <<<"$out")" -eq 2 ]] || fail 'replacement diff: both values must be redacted'
grep -Fq '# forces replacement' <<<"$out" || fail 'replacement diff: the trailing comment changed'

# 4. Output without an id is unchanged, byte for byte.
plain=$'Terraform has been successfully initialized!\nNo changes. Your infrastructure matches the configuration.'
out="$(printf '%s\n' "$plain" | scripts/redact-terraform-output.sh)"
[[ "$out" == "$plain" ]] || fail 'plain output changed'

# 5. run-redacted.sh keeps the exit status of the command, redacts, and writes the log.
log="$workdir/terraform.log"
set +e
scripts/run-redacted.sh "$log" bash -c "echo 'aws_apigatewayv2_api.api: Creation complete after 1s [id=$id]'; echo 'Error: boom for $id' >&2; exit 3" >"$workdir/stdout" 2>&1
status=$?
set -e
[[ "$status" -eq 3 ]] || fail "run-redacted.sh returned $status instead of 3"
assert_no_id "$(cat "$workdir/stdout")" 'run-redacted stdout'
assert_no_id "$(cat "$log")" 'run-redacted log'
grep -Fq 'Error: boom for ***' "$log" || fail 'run-redacted.sh: stderr was not captured and redacted'

# 6. The post-run check passes on a redacted log and fails on a leaked id or host.
cat > "$workdir/aws" <<'FAKE'
#!/usr/bin/env bash
printf '%s\n' "${FAKE_IDS:-}"
FAKE
chmod +x "$workdir/aws"
export AWS_CLI="$workdir/aws"
export FAKE_IDS="$id"

scripts/check-terraform-log-redaction.sh stage-certlab-api us-east-1 "$log" >/dev/null || fail 'the check failed on a redacted log'
printf 'leak %s here\n' "$id" > "$workdir/leaked.log"
if scripts/check-terraform-log-redaction.sh stage-certlab-api us-east-1 "$workdir/leaked.log" >"$workdir/check-out" 2>&1; then fail 'the check passed on a leaked id'; fi
assert_no_id "$(cat "$workdir/check-out")" 'the check output'
printf 'url https://zzz999yyy8.execute-api.us-east-1.amazonaws.com/\n' > "$workdir/leaked-host.log"
if scripts/check-terraform-log-redaction.sh stage-certlab-api us-east-1 "$workdir/leaked-host.log" >/dev/null 2>&1; then fail 'the check passed on a leaked host'; fi
scripts/check-terraform-log-redaction.sh stage-certlab-api us-east-1 "$workdir/missing.log" >/dev/null || fail 'the check failed when there is no log'

printf 'Redaction tests passed.\n'

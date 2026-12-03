#!/usr/bin/env bash
# Post-run check: fails if the redacted Terraform log still contains the stage HTTP API id or an
# unredacted execute-api host name. It prints only a generic message, never the id.
#
#   scripts/check-terraform-log-redaction.sh <api-name> <region> <log-file>
#
# The log file is the redacted copy that scripts/run-redacted.sh wrote, which is what the job log
# shows. If this check fails, delete the logs of the run in GitHub (Actions, the run, Delete all logs).
# Set AWS_CLI to replace the `aws` command in tests.

set -euo pipefail

if [[ $# -ne 3 ]]; then
  printf 'Usage: %s <api-name> <region> <log-file>\n' "$0" >&2
  exit 2
fi

api_name="$1"
region="$2"
log_file="$3"
aws_cli="${AWS_CLI:-aws}"

if [[ ! -f "$log_file" ]]; then
  echo 'No Terraform log to check.'
  exit 0
fi

leaked=0

if grep -Eq '[a-z0-9]\.execute-api\.' "$log_file"; then
  leaked=1
fi

ids="$("$aws_cli" apigatewayv2 get-apis --region "$region" \
  --query "Items[?Name=='${api_name}'].ApiId" --output text)"

for id in $ids; do
  if [[ "$id" =~ ^[a-z0-9]{8,12}$ ]] && grep -Fq -- "$id" "$log_file"; then
    leaked=1
  fi
done

if [[ "$leaked" -ne 0 ]]; then
  echo '::error::The HTTP API id or URL is in the Terraform log. Delete the logs of this run in GitHub (Actions, the run, Delete all logs).'
  exit 1
fi

echo 'Terraform log redaction check passed.'

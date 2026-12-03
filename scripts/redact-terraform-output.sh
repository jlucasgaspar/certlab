#!/usr/bin/env bash
# Redacts the stage HTTP API id from Terraform output, line by line, from stdin to stdout.
#
#   terraform apply ... 2>&1 | scripts/redact-terraform-output.sh
#
# The API id is the secret: the default execute-api URL derives from it. Terraform prints it in
# "[id=...]" lines of aws_apigatewayv2_api, in diffs (api_id, source_arn) and in error messages that
# quote an API Gateway URL. This filter is narrow on purpose, and it changes nothing else:
#
#   1. It learns the id from "aws_apigatewayv2_api.<name>: ... [id=<id>]" lines (creation and
#      refresh), and from provider errors such as "reading API Gateway v2 API (<id>): ...", and
#      replaces that id everywhere, starting on the line where it is learned.
#   2. It replaces the id in any execute-api host name (<id>.execute-api.<region>.amazonaws.com),
#      in any execute-api ARN (arn:aws:execute-api:<region>:<account>:<id>/...), in API Gateway
#      paths (/apis/<id>) and in `api_id = "..."` attributes, even before an id was learned.
#
# Each replacement is the text *** . The script exits non-zero if awk fails, and callers run it with
# `set -o pipefail`, so a failing filter fails the step instead of printing unfiltered output.

set -euo pipefail

exec awk '
function redact_arns(line,    out, seg, parts, n) {
  out = ""
  while (match(line, /execute-api:[a-z0-9-]*:[0-9]*:[a-z0-9]+/)) {
    seg = substr(line, RSTART, RLENGTH)
    n = split(seg, parts, ":")
    out = out substr(line, 1, RSTART - 1) parts[1] ":" parts[2] ":" parts[3] ":***"
    line = substr(line, RSTART + RLENGTH)
  }
  return out line
}

{
  line = $0

  # A provider error can quote the id before any "[id=...]" line was printed, for example when
  # CreateApi succeeds and the read right after fails: "API Gateway v2 API (<id>)", "Stage (<id>/...)".
  if (match(line, /API Gateway v2 (API|Stage|Route|Integration)[^(]*\([a-z0-9]+[\/)]/)) {
    seg = substr(line, RSTART, RLENGTH)
    sub(/^.*\(/, "", seg)
    sub(/[\/)]$/, "", seg)
    if (length(seg) >= 8 && length(seg) <= 12) {
      learned[seg] = 1
    }
  }

  # Learn the id before redacting, so the line that announces it is redacted too.
  if (match(line, /aws_apigatewayv2_api\.[A-Za-z0-9_-]+: .*\[id=[a-z0-9]+\]/)) {
    seg = substr(line, RSTART, RLENGTH)
    if (match(seg, /\[id=[a-z0-9]+\]/)) {
      learned[substr(seg, RSTART + 4, RLENGTH - 5)] = 1
    }
  }

  line = redact_arns(line)
  gsub(/[a-z0-9]+\.execute-api\./, "***.execute-api.", line)
  gsub(/\/apis\/[a-z0-9]+/, "/apis/***", line)
  gsub(/api_id[ ]*=[ ]*"[^"]*"/, "api_id = \"***\"", line)
  # A replacement diff shows both values: api_id = "old" -> "new".
  gsub(/api_id = "\*\*\*" -> "[^"]*"/, "api_id = \"***\" -> \"***\"", line)
  for (id in learned) {
    gsub(id, "***", line)
  }

  print line
  fflush()
}
'

#!/usr/bin/env bash
# Checks a running stack against what the design promises.
# Reads: ALB_URL CLUSTER SERVICE DB_ID REGION (set by `make verify-live`).
set -uo pipefail

: "${ALB_URL:?}" "${CLUSTER:?}" "${SERVICE:?}" "${DB_ID:?}" "${REGION:?}"

failures=0

check() { # check "<description>" <command...>
  local description=$1
  shift
  if "$@" >/dev/null 2>&1; then
    printf '  PASS  %s\n' "$description"
  else
    printf '  FAIL  %s\n' "$description"
    failures=$((failures + 1))
  fi
}

http_200() {
  [ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "$1")" = "200" ]
}

tasks_span_two_azs() {
  local arns zones
  arns=$(aws ecs list-tasks --region "$REGION" --cluster "$CLUSTER" \
    --service-name "$SERVICE" --desired-status RUNNING \
    --query 'taskArns' --output text)
  [ -n "$arns" ] && [ "$arns" != "None" ] || return 1
  # shellcheck disable=SC2086
  zones=$(aws ecs describe-tasks --region "$REGION" --cluster "$CLUSTER" --tasks $arns \
    --query 'tasks[].availabilityZone' --output text | tr '\t' '\n' | sort -u | wc -l)
  [ "$zones" -ge 2 ]
}

no_task_has_public_ip() {
  local setting
  setting=$(aws ecs describe-services --region "$REGION" --cluster "$CLUSTER" \
    --services "$SERVICE" \
    --query 'services[0].networkConfiguration.awsvpcConfiguration.assignPublicIp' --output text)
  [ "$setting" = "DISABLED" ]
}

db_field_is() { # db_field_is <jmespath field> <expected>
  local value
  value=$(aws rds describe-db-instances --region "$REGION" --db-instance-identifier "$DB_ID" \
    --query "DBInstances[0].$1" --output text)
  [ "$value" = "$2" ]
}

echo "Verifying $ALB_URL"
check "load balancer answers /healthz"               http_200 "$ALB_URL/healthz"
check "tasks reach the database (/readyz)"           http_200 "$ALB_URL/readyz"
check "running tasks span at least two AZs"          tasks_span_two_azs
check "tasks have no public IP"                      no_task_has_public_ip
check "database is not publicly accessible"          db_field_is PubliclyAccessible False
check "database storage is encrypted"                db_field_is StorageEncrypted True

if [ "$failures" -gt 0 ]; then
  echo "$failures check(s) failed."
  exit 1
fi
echo "All checks passed."

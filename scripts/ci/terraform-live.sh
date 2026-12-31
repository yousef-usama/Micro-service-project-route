#!/usr/bin/env bash
# Plans or applies the production environment. Needs AWS access, unlike terraform.sh.
#   ./scripts/ci/terraform-live.sh plan
#   ./scripts/ci/terraform-live.sh apply <add>/<change>/<destroy>
# apply makes a new plan and stops unless its counts match the approved ones.
#
# The repository is public, and so are its logs. Only a summary is printed. In
# error messages, account IDs and IP addresses are hidden.
set -euo pipefail
cd "$(dirname "$0")/../../infra/terraform/envs/prod"
: "${TF_STATE_BUCKET:?}" "${TF_VAR_admin_principal_arn:?}" "${TF_VAR_api_allowed_cidrs:?}"
export TF_IN_AUTOMATION=1 TF_INPUT=0
action=${1:-} expected=${2:-}
case "$action" in
  plan) ;;
  apply) [[ $expected =~ ^[0-9]+/[0-9]+/[0-9]+$ ]] || { echo "::error::Give the approved counts, such as 50/0/0"; exit 2; } ;;
  *) sed -n '2,5p' "$0"; exit 2 ;;
esac

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
hide() { sed -E 's/[0-9]{12}/<account>/g; s/([0-9]{1,3}\.){3}[0-9]{1,3}/<ip>/g'; }
quiet() { # Runs a command without its output. Shows only the errors if it fails.
  if ! "$@" -no-color >"$work/log" 2>&1; then
    sed -n '/Error:/,$p' "$work/log" | hide
    echo "::error::terraform $action failed"
    exit 1
  fi
}

quiet terraform init -lockfile=readonly -backend-config="bucket=$TF_STATE_BUCKET"
quiet terraform plan -lock-timeout=2m -out="$work/plan"
terraform show -json "$work/plan" >"$work/plan.json"

count() { jq --arg a "$1" '[.resource_changes[]? | select(.change.actions | index($a))] | length' "$work/plan.json"; }
counts="$(count create)/$(count update)/$(count delete)"
{
  echo "### Production plan: $counts (add/change/destroy)"
  echo
  jq -r '.resource_changes[]? | select(.change.actions | . != ["no-op"] and . != ["read"])
    | "- \(.change.actions | join(" and ")): `\(.address)`"' "$work/plan.json"
} | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"

if [ "$action" = apply ]; then
  if [ "$counts" != "$expected" ]; then
    echo "::error::The plan is now $counts, but $expected was approved. Nothing was applied."
    exit 1
  fi
  quiet terraform apply -lock-timeout=2m "$work/plan"
  echo "Applied $counts" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
fi

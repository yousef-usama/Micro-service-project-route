#!/usr/bin/env bash
# Plans or applies the production environment. Needs AWS access, unlike terraform.sh.
#   ./scripts/ci/terraform-live.sh plan
#   ./scripts/ci/terraform-live.sh apply <plan ID>
# apply makes a new plan and stops unless its ID is the approved one. The ID is the
# add/change/destroy counts and a hash of every planned value. The account ID, the
# administrator and the allowed addresses are left out of the hash, because the ID
# is public and they could be guessed from it.
#
# The repository is public, and so are its logs. Only a summary is printed. In
# error messages, account IDs and IP addresses are hidden.
#
# In GitHub Actions it logs in itself. aws-actions/configure-aws-credentials always
# prints the role's unique ID, and the account ID can be decoded from that.
set -euo pipefail
cd "$(dirname "$0")/../../infra/terraform/envs/prod"
: "${TF_STATE_BUCKET:?}" "${TF_VAR_admin_principal_arn:?}" "${TF_VAR_api_allowed_cidrs:?}"
export TF_IN_AUTOMATION=1 TF_INPUT=0
action=${1:-} expected=${2:-}
case "$action" in
  plan) ;;
  apply) [[ $expected =~ ^[0-9]+/[0-9]+/[0-9]+-[0-9a-f]{12}$ ]] || { echo "::error::Give the approved plan ID, such as 50/0/0-0123456789ab"; exit 2; } ;;
  *) sed -n '2,8p' "$0"; exit 2 ;;
esac

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
hide() { sed -E 's/[0-9]{12}/<account>/g; s/A[A-Z]{3}[A-Z2-7]{12,}/<id>/g; s/([0-9]{1,3}\.){3}[0-9]{1,3}/<ip>/g'; }
quiet() { # Runs a command without its output. Shows only the errors if it fails.
  if ! "$@" -no-color >"$work/log" 2>&1; then
    sed -n '/Error:/,$p' "$work/log" | hide
    echo "::error::terraform $action failed"
    exit 1
  fi
}

login() { # Exchanges GitHub's OIDC token for one-hour AWS credentials.
  local token credentials
  token=$(curl -fsS --retry 3 --max-time 20 -H "Authorization: bearer $ACTIONS_ID_TOKEN_REQUEST_TOKEN" \
    "$ACTIONS_ID_TOKEN_REQUEST_URL&audience=sts.amazonaws.com" | jq -er .value)
  echo "::add-mask::$token"
  if ! credentials=$(aws sts assume-role-with-web-identity --role-arn "$AWS_ROLE_ARN" \
    --role-session-name GitHubActions --web-identity-token "$token" \
    --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text 2>"$work/log"); then
    hide <"$work/log"
    echo "::error::could not log in to AWS"
    exit 1
  fi
  read -r AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN <<<"$credentials"
  printf '::add-mask::%s\n' "$AWS_ACCESS_KEY_ID" "$AWS_SECRET_ACCESS_KEY" "$AWS_SESSION_TOKEN"
  export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
}

if [ -n "${AWS_ROLE_ARN:-}" ]; then login; fi
quiet terraform init -lockfile=readonly -backend-config="bucket=$TF_STATE_BUCKET"
# A plan that is only shown needs no lock. If its job were cancelled, the lock would
# stay behind and block later runs.
lock=-lock=false
if [ "$action" = apply ]; then lock=-lock-timeout=2m; fi
quiet terraform plan "$lock" -out="$work/plan"
if ! terraform show -json "$work/plan" >"$work/plan.json" 2>"$work/log"; then
  hide <"$work/log"
  echo "::error::terraform show failed"
  exit 1
fi

count() { jq --arg a "$1" '[.resource_changes[]? | select(.change.actions | index($a))] | length' "$work/plan.json"; }
account=$(aws sts get-caller-identity --query Account --output text)
hash=$(jq -cS --arg account "$account" --arg admin "$TF_VAR_admin_principal_arn" --argjson cidrs "$TF_VAR_api_allowed_cidrs" '
  {
    resources: [.resource_changes[]? | {address, change: (.change | {actions, before, after, after_unknown})}] | sort_by(.address),
    outputs: .output_changes
  }
  | walk(if type == "string" then
      reduce ($cidrs + [$admin, $account])[] as $private (.; split($private) | join("<private>"))
    else . end)' "$work/plan.json" | shasum -a 256 | cut -c1-12)
id="$(count create)/$(count update)/$(count delete)-$hash"
{
  echo "### Production plan: $id"
  echo
  echo "The numbers are add/change/destroy. To apply exactly this plan, use the whole ID."
  echo
  jq -r '.resource_changes[]? | select(.change.actions | . != ["no-op"] and . != ["read"])
    | "- \(.change.actions | join(" and ")): `\(.address)`"' "$work/plan.json"
} | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"

if [ "$action" = apply ]; then
  if [ "$id" != "$expected" ]; then
    echo "::error::The plan is now $id, but $expected was approved. Nothing was applied."
    exit 1
  fi
  quiet terraform apply -lock-timeout=2m "$work/plan"
  echo "Applied $id" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
fi

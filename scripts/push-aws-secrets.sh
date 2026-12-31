#!/usr/bin/env bash
# Uploads the secrets from ./secrets to AWS Secrets Manager. Run it from a laptop, so
# the values never enter Terraform's state or a pipeline.
#   GHCR_USER=<github-user> GHCR_TOKEN_FILE=<path> ./scripts/push-aws-secrets.sh
# The token needs only read:packages. Values are not printed.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${GHCR_USER:?}" "${GHCR_TOKEN_FILE:?}"
[ -s "$GHCR_TOKEN_FILE" ] || { echo "the token file is missing or empty" >&2; exit 1; }
export AWS_REGION=${AWS_REGION:-eu-north-1} AWS_PAGER=""
./scripts/generate-secrets.sh >/dev/null 2>&1 || true # creates only missing ones
umask 077
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

names=(db_password redis_password jwt_secret internal_token admin_password metrics_password)
files=()
for name in "${names[@]}"; do files+=(--rawfile "$name" "secrets/$name"); done
jq -n "${files[@]}" '$ARGS.named | map_values(rtrimstr("\n"))' >"$work/app"
[ "$(jq '[.[] | select(length >= 32)] | length' "$work/app")" -eq 6 ] || { echo "a secret is missing or too short" >&2; exit 1; }

tr -d '[:space:]' <"$GHCR_TOKEN_FILE" >"$work/token"
jq -n --arg user "$GHCR_USER" --rawfile token "$work/token" \
  '{auths: {"ghcr.io": {auth: ("\($user):\($token)" | @base64)}}}' >"$work/ghcr-pull"

# Kept when it exists, so that running this again does not change the password.
if error=$(aws secretsmanager get-secret-value --secret-id microshop/grafana-admin 2>&1 >/dev/null); then
  echo "kept microshop/grafana-admin"
elif [[ $error != *ResourceNotFoundException* ]]; then
  # Not proof that there is no password yet, so do not overwrite it.
  echo "cannot read microshop/grafana-admin: $error" >&2
  exit 1
else
  openssl rand -hex 24 | tr -d '\n' >"$work/password"
  jq -n --rawfile password "$work/password" '{username: "admin", password: $password}' >"$work/grafana-admin"
fi

for name in app ghcr-pull grafana-admin; do
  [ -f "$work/$name" ] || continue
  # file:// keeps the value out of the process list.
  aws secretsmanager put-secret-value --secret-id "microshop/$name" --secret-string "file://$work/$name" >/dev/null
  echo "uploaded microshop/$name"
done

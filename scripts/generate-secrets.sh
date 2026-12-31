#!/usr/bin/env bash
# Generates strong random secrets into ./secrets (gitignored).
#   ./scripts/generate-secrets.sh            # create any that are missing; never overwrites
#   ./scripts/generate-secrets.sh --force    # replace existing secrets
#   ./scripts/generate-secrets.sh --k8s      # also load them into Kubernetes (current context)
# With --k8s, set GHCR_USER and GHCR_TOKEN_FILE to create the image pull secret too.
set -euo pipefail
cd "$(dirname "$0")/.."

DIR=secrets
NAMESPACE=microshop
FORCE=false
K8S=false
for arg in "$@"; do
  case $arg in
    --force) FORCE=true ;;
    --k8s) K8S=true ;;
    -h | --help) sed -n '2,6p' "$0"; exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done
command -v openssl >/dev/null || { echo "openssl is required" >&2; exit 1; }

NAMES=(db_password redis_password jwt_secret internal_token admin_password metrics_password)

# Only the owner can enter the directory. The files are world-readable inside it
# because containers read them as different non-root users.
mkdir -p "$DIR"
chmod 700 "$DIR"

existing=0
for name in "${NAMES[@]}"; do [ ! -s "$DIR/$name" ] || existing=$((existing + 1)); done

if [ "$existing" -eq "${#NAMES[@]}" ] && [ "$FORCE" = false ]; then
  echo "secrets already exist in $DIR/ (use --force to replace them)"
  [ "$K8S" = true ] || exit 1
else
  for name in "${NAMES[@]}"; do
    # Existing secrets are kept unless --force is given, so a newly added one can be filled in.
    [ "$FORCE" = true ] || [ ! -s "$DIR/$name" ] || continue
    rm -f "${DIR:?}/${name:?}"
    openssl rand -hex 32 | tr -d '\n' >"$DIR/$name" # 256 bits
    chmod 444 "$DIR/$name"
  done
  echo "generated $([ "$FORCE" = true ] && echo "${#NAMES[@]}" || echo $((${#NAMES[@]} - existing))) secrets in $DIR/"
  if [ "$FORCE" = true ]; then
    echo "note: existing databases keep the old database and admin passwords; recreate the volumes or change them by hand"
  fi
fi

if [ "$K8S" = true ]; then
  kubectl apply -f deploy/namespace.yaml >/dev/null
  args=()
  for name in "${NAMES[@]}"; do args+=("--from-file=$name=$DIR/$name"); done
  kubectl -n "$NAMESPACE" create secret generic microshop-secrets "${args[@]}" --dry-run=client -o yaml |
    kubectl apply --server-side --force-conflicts -f - >/dev/null
  echo "applied secret microshop-secrets in namespace $NAMESPACE"
  if [ -n "${GHCR_USER:-}" ] && [ -n "${GHCR_TOKEN_FILE:-}" ]; then
    # Fed through file descriptors, so the token is never in the process list or on disk.
    auth=$({ printf '%s:' "$GHCR_USER"; tr -d '\n' <"$GHCR_TOKEN_FILE"; } | openssl base64 -A)
    kubectl -n "$NAMESPACE" create secret generic ghcr-pull --type=kubernetes.io/dockerconfigjson \
      --from-file=.dockerconfigjson=<(printf '{"auths":{"ghcr.io":{"auth":"%s"}}}' "$auth") \
      --dry-run=client -o yaml |
      kubectl apply --server-side --force-conflicts -f - >/dev/null
    echo "applied image pull secret ghcr-pull in namespace $NAMESPACE"
  fi
fi
echo "to see the admin password: cat $DIR/admin_password"

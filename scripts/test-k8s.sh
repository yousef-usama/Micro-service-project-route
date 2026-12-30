#!/usr/bin/env bash
# Runs scripts/test.sh against the stack in the current Kubernetes context.
# The tests check Postgres, Redis and product-service directly, so this opens
# temporary port-forwards. Nothing in the cluster is exposed.
set -euo pipefail
cd "$(dirname "$0")/.."
pids=()
cleanup() { kill "${pids[@]}" 2>/dev/null || true; }
trap cleanup EXIT
forward() { # resource local-port remote-port
  kubectl -n microshop port-forward "$1" "$2:$3" >/dev/null &
  pids+=($!)
}
forward svc/gateway 18080 8080
forward svc/product-service 13002 3002
forward svc/postgres 15432 5432
forward svc/redis 16379 6379
for _ in $(seq 1 30); do
  curl -fsS http://localhost:18080/api/health && break
  sleep 1
done
echo
GATEWAY_URL=http://localhost:18080 ./scripts/test-stack.sh

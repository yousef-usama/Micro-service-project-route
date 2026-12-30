#!/usr/bin/env bash
# Checks that the gateway recovers from a Redis outage even if it was started
# while Redis was down (see "Startup loader" in docs/DOCUMENTATION.md).
# Interrupts the shop for about a minute: do not run it against a live system.
set -euo pipefail
k() { kubectl -n microshop "$@"; }

echo "1. stop Redis, then restart the gateways while it is down"
k scale statefulset/redis --replicas=0
k wait --for=delete pod/redis-0 --timeout=60s
k delete pod -l app.kubernetes.io/name=gateway
sleep 8

echo "2. start Redis and wait for the gateways"
k scale statefulset/redis --replicas=1
k rollout status statefulset/redis --timeout=60s
k rollout status deployment/gateway --timeout=100s

echo "3. replace Redis while the gateways are running"
k delete pod redis-0
k rollout status statefulset/redis --timeout=60s
sleep 20

if k wait --for=condition=Ready pod -l app.kubernetes.io/name=gateway --timeout=15s; then
  echo "PASS: every gateway reconnected"
else
  echo "FAIL: a gateway did not reconnect"
  exit 1
fi

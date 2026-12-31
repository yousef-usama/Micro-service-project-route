#!/usr/bin/env bash
# Runs the unmodified scripts/test.sh against a stack that uses generated secrets.
#   docker compose -f docker-compose.yml -f docker-compose.test.yml up -d --build --wait
#   ./scripts/test-stack.sh
# For Kubernetes, port-forward the same four endpoints first (see docs/DOCUMENTATION.md).
set -euo pipefail
cd "$(dirname "$0")/.."

# scripts/test.sh skips the browser tests if Playwright is missing. Don't let CI do that silently.
if [ "${CI:-}" = true ] && ! (cd tests && node -e "require.resolve('playwright')" 2>/dev/null); then
  echo "::error::Playwright is not installed, so the browser tests would be skipped"
  exit 1
fi

secret() { cat "secrets/$1"; }

export GATEWAY_URL=${GATEWAY_URL:-http://localhost:8080}
export PRODUCT_DIRECT_URL=${PRODUCT_DIRECT_URL:-http://localhost:13002}
ADMIN_PASSWORD=$(secret admin_password)
REDIS_URL="redis://:$(secret redis_password)@localhost:${TEST_REDIS_PORT:-16379}"
DATABASE_BASE_URL="postgres://app:$(secret db_password)@localhost:${TEST_PG_PORT:-15432}"
export ADMIN_PASSWORD REDIS_URL DATABASE_BASE_URL
exec ./scripts/test.sh

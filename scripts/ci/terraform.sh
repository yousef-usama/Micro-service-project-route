#!/usr/bin/env bash
# Terraform checks, the same locally and in terraform.yml. No AWS access needed.
#   ./scripts/ci/terraform.sh validate | checkov | test
set -euo pipefail
cd "$(dirname "$0")/../../infra/terraform"
export TF_IN_AUTOMATION=1 TF_INPUT=0
export TF_PLUGIN_CACHE_DIR="${TF_PLUGIN_CACHE_DIR:-$HOME/.terraform.d/plugin-cache}"
mkdir -p "$TF_PLUGIN_CACHE_DIR"
dirs=(bootstrap envs/prod modules/*)

# Modules use the production lock file: they are tested with the provider version
# that gets deployed, and it is downloaded only once.
init() {
  case $1 in modules/*) cp envs/prod/.terraform.lock.hcl "$1/" ;; esac
  terraform -chdir="$1" init -backend=false -lockfile=readonly -no-color >/dev/null
}

case "${1:-}" in
  validate)
    terraform fmt -check -diff -recursive
    tflint --init >/dev/null
    for dir in "${dirs[@]}"; do
      init "$dir"
      echo "== $dir"
      terraform -chdir="$dir" validate -no-color
      tflint --chdir="$dir" --config="$PWD/.tflint.hcl"
    done
    ;;
  checkov)
    # Prove first that the scan can fail.
    if checkov -d tests/insecure-example --config-file .checkov.yaml --compact --quiet >/dev/null 2>&1; then
      echo "::error::Checkov accepted the insecure example, so this check cannot be trusted"
      exit 1
    fi
    echo "Checkov rejects the insecure example, as it should"
    # Checkov only counts files it cannot read. Unscanned code must not pass.
    report=$(mktemp)
    checkov -d . --config-file .checkov.yaml --skip-path tests/ "${@:2}" | tee "$report"
    if grep -q "Parsing errors: [1-9]" "$report"; then
      echo "::error::Checkov could not read every file"
      exit 1
    fi
    ;;
  test)
    failed=0
    for dir in "${dirs[@]}"; do
      init "$dir"
      echo "== $dir"
      terraform -chdir="$dir" test -no-color || failed=1
    done
    exit "$failed"
    ;;
  *)
    sed -n '2,3p' "$0"
    exit 2
    ;;
esac

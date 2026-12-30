#!/usr/bin/env bash
# The vulnerability gate. Used by the pipeline and by its self-test, so both
# always apply the same rules.
#   scan-image.sh <image archive (docker save format)> <report name>
# Exit codes: 0 clean, 10 fixable HIGH/CRITICAL findings, anything else = scan error.
set -euo pipefail
archive=$1
name=$2
TRIVY=${TRIVY_IMAGE:-ghcr.io/aquasecurity/trivy:0.77.0@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36}
mkdir -p artifacts/reports artifacts/trivy-cache

trivy() {
  docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp \
    -v "$PWD:$PWD" -w "$PWD" "$TRIVY" --cache-dir "$PWD/artifacts/trivy-cache" --quiet "$@"
}

# Full report for the record: every severity, fixable or not.
trivy image --input "$archive" --scanners vuln,secret --format json -o "artifacts/reports/$name.json"
trivy convert --format table -o "artifacts/reports/$name.txt" "artifacts/reports/$name.json"

# The gate.
code=0
trivy image --input "$archive" --scanners vuln,secret --severity HIGH,CRITICAL \
  --ignore-unfixed --exit-code 10 --format table || code=$?
case $code in
  0) echo "PASS $name: no fixable HIGH/CRITICAL findings" ;;
  10) echo "FAIL $name: fixable HIGH/CRITICAL findings" ;;
  *) echo "ERROR $name: the scan itself failed (exit $code)" ;;
esac
exit "$code"

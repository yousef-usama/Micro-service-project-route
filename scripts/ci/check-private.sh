#!/usr/bin/env bash
# Fails if any of the given GHCR images can be read without logging in.
# Usage: check-private.sh <ghcr.io/owner/name:tag>...
set -euo pipefail
failed=0
for image in "$@"; do
  repository=${image#ghcr.io/}
  repository=${repository%:*}
  # GHCR gives anonymous visitors a token for public packages only. This shows
  # up before the image itself becomes downloadable.
  reply=$(curl -sS --retry 3 --max-time 20 \
    "https://ghcr.io/token?service=ghcr.io&scope=repository:$repository:pull") || reply=
  if jq -e '.token' >/dev/null 2>&1 <<<"$reply"; then
    echo "::error::$image is public"
    failed=1
  # Only a refusal counts as private: a network error must not pass the check.
  elif jq -e '.errors[0].code | . == "UNAUTHORIZED" or . == "DENIED"' >/dev/null 2>&1 <<<"$reply"; then
    echo "$image: anonymous access refused"
  else
    echo "::error::could not check $image"
    failed=1
  fi
done
exit "$failed"

#!/usr/bin/env bash
# Fails if an image can be read from the registry without logging in.
# Usage: check-private.sh <image reference>
set -euo pipefail
image=$1
if output=$(skopeo inspect --raw --no-creds "docker://$image" 2>&1 >/dev/null); then
  echo "::error::$image can be pulled without logging in"
  exit 1
fi
# Only a refusal counts as private: a network error must not pass the check.
if grep -qiE "unauthorized|denied|forbidden" <<<"$output"; then
  echo "$image: anonymous pull refused"
else
  echo "::error::could not check $image: $output"
  exit 1
fi

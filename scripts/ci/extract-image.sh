#!/usr/bin/env bash
# Extracts one platform of a built image into the "docker save" format.
#   extract-image.sh <name> <amd64|arm64> <output.tar> <repo:tag>
set -euo pipefail
skopeo copy --quiet --override-os linux --override-arch "$2" \
  "oci-archive:artifacts/images/$1.tar" "docker-archive:$3:$4"

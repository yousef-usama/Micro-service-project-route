#!/usr/bin/env bash
# Builds every image once, for amd64 and arm64, into artifacts/images/<name>.tar.
# Later steps test, scan and push these exact files; nothing is rebuilt.
#   IMAGE_TAG=<sha> [PLATFORMS=linux/arm64] scripts/ci/build-images.sh
set -euo pipefail
: "${IMAGE_TAG:?set IMAGE_TAG to the git commit SHA}"
export IMAGE_TAG
PLATFORMS=${PLATFORMS:-linux/amd64,linux/arm64}
mkdir -p artifacts/images

args=()
for target in gateway user-service product-service order-service notification-service postgres redis; do
  args+=(--set "$target.output=type=oci,dest=artifacts/images/$target.tar")
  if [ "${GHA_CACHE:-false}" = true ]; then
    args+=(--set "$target.cache-from=type=gha,scope=$target" --set "$target.cache-to=type=gha,mode=max,scope=$target")
  fi
done
docker buildx bake -f docker-compose.yml --provenance=false --set "*.platform=$PLATFORMS" "${args[@]}"

#!/usr/bin/env bash
# Commits a new image tag for production. Argo CD deploys it from git.
#   scripts/ci/release.sh <commit SHA>
# The database images are pinned separately and change only by hand.
set -euo pipefail
cd "$(dirname "$0")/../.."
tag=${1:?image tag}
[[ $tag =~ ^[0-9a-f]{40}$ ]] || { echo "not a full commit SHA: $tag" >&2; exit 1; }
values=deploy/helm/microshop/values-prod.yaml

for _ in 1 2 3; do
  # The first "tag" below "image:".
  sed -i.bak "/^image:/,/^[a-z]/ s/^  tag: .*/  tag: $tag/" "$values" && rm "$values.bak"
  if git diff --quiet -- "$values"; then
    echo "production already uses $tag"
    exit 0
  fi
  git -c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
    commit --quiet -m "Release ${tag:0:7} to production" -- "$values"
  if git push --quiet origin HEAD:main; then
    echo "released $tag"
    exit 0
  fi
  # Someone else pushed in the meantime: start again from their version.
  git fetch --quiet origin main
  git reset --quiet --hard origin/main
done
exit 1

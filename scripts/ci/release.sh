#!/usr/bin/env bash
# Commits a new image tag for production. Argo CD deploys it from git.
#   scripts/ci/release.sh <commit SHA>
# Refuses to replace a newer version, for example when an old pipeline is run again.
# To go back on purpose, revert the release commit. Needs the full git history.
# The database images are pinned separately and change only by hand.
set -euo pipefail
cd "$(dirname "$0")/../.."
tag=${1:?image tag}
[[ $tag =~ ^[0-9a-f]{40}$ ]] || { echo "not a full commit SHA: $tag" >&2; exit 1; }
values=deploy/helm/microshop/values-prod.yaml

for _ in 1 2 3; do
  # Both commands use the first "tag" below "image:".
  current=$(sed -n '/^image:/,/^[a-z]/ s/^  tag: //p' "$values")
  if ! git merge-base --is-ancestor "$current" "$tag"; then
    echo "not released: $tag is not newer than $current, which production uses" >&2
    exit 1
  fi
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

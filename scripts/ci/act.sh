#!/usr/bin/env bash
# Runs the CI workflow locally with act, on a clean clone of the last commit.
#   ./scripts/ci/act.sh                 # everything a pull request runs
#   ./scripts/ci/act.sh -j lint         # one job (extra arguments go to act)
# Not possible locally: CodeQL upload, keyless signing and the push to GHCR.
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
echo "working copy: $work"
origin=$(git remote get-url origin)
git clone --quiet "$PWD" "$work/repo"
cd "$work/repo"
git remote set-url origin "$origin" # act reads the repository owner from here
# --bind: the jobs start containers that mount files from this directory, so its
# path must be the same inside and outside the act container.
exec act pull_request -W .github/workflows/ci.yml --bind \
  -P ubuntu-24.04=ghcr.io/catthehacker/ubuntu:act-24.04 \
  --artifact-server-path "$work/artifacts" --rm "$@"

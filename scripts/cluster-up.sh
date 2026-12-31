#!/usr/bin/env bash
# After Terraform has created the cluster: connects to it, uploads the secrets, and
# installs Argo CD, which installs everything else from git. Safe to run again.
#   GHCR_USER=<github-user> GHCR_TOKEN_FILE=<path> TF_STATE_BUCKET=<bucket> ./scripts/cluster-up.sh
# Uses its own kubeconfig, ~/.kube/microshop-eks, and leaves the default one alone.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${TF_STATE_BUCKET:?}" "${GHCR_USER:?}" "${GHCR_TOKEN_FILE:?}"
export AWS_REGION=${AWS_REGION:-eu-north-1} AWS_PAGER="" KUBECONFIG="$HOME/.kube/microshop-eks" KUBE_CONTEXT=microshop-eks

terraform -chdir=infra/terraform/envs/prod init -input=false -lockfile=readonly \
  -backend-config="bucket=$TF_STATE_BUCKET" >/dev/null
output() { terraform -chdir=infra/terraform/envs/prod output -raw "$1"; }
cluster=$(output cluster_name)
VPC_ID=$(output vpc_id)
AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export VPC_ID AWS_ACCOUNT_ID

aws eks update-kubeconfig --name "$cluster" --alias "$KUBE_CONTEXT" >/dev/null
kubectl wait --for=condition=Ready nodes --all --timeout=5m

./scripts/push-aws-secrets.sh
kubectl apply -f deploy/namespace.yaml >/dev/null
./scripts/argocd-bootstrap.sh
echo "To use kubectl: export KUBECONFIG=$KUBECONFIG"

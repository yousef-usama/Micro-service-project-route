#!/usr/bin/env bash
# Installs Argo CD and hands the cluster over to git. Safe to run again.
# Run scripts/generate-secrets.sh --k8s first.
#   KUBE_CONTEXT=<context> ./scripts/argocd-bootstrap.sh
# Optional: REPO_URL, REVISION and ENVIRONMENT (which values files to use).
set -euo pipefail
cd "$(dirname "$0")/.."
: "${KUBE_CONTEXT:?set KUBE_CONTEXT to the cluster to install into}"
REPO_URL=${REPO_URL:-https://github.com/yousef-usama/Micro-service-project-route}
REVISION=${REVISION:-main}
ENVIRONMENT=${ENVIRONMENT:-prod}
ARGOCD_CHART_VERSION=10.21.2
k() { kubectl --context "$KUBE_CONTEXT" "$@"; }

k -n microshop get secret microshop-secrets >/dev/null

echo "Grafana admin password"
k create namespace monitoring --dry-run=client -o yaml | k apply -f - >/dev/null
if ! k -n monitoring get secret grafana-admin >/dev/null 2>&1; then
  k -n monitoring create secret generic grafana-admin --from-literal=username=admin \
    --from-file=password=<(openssl rand -hex 24 | tr -d '\n') >/dev/null
fi

echo "Argo CD $ARGOCD_CHART_VERSION"
helm --kube-context "$KUBE_CONTEXT" upgrade --install argocd argo-cd \
  --repo https://argoproj.github.io/argo-helm --version "$ARGOCD_CHART_VERSION" \
  -n argocd --create-namespace -f deploy/argocd/argocd-values.yaml --wait --timeout 8m >/dev/null

echo "Root application"
k apply -f - >/dev/null <<YAML
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: root
  namespace: argocd
spec:
  project: default
  destination: { server: https://kubernetes.default.svc, namespace: argocd }
  source:
    repoURL: $REPO_URL
    targetRevision: $REVISION
    path: deploy/argocd/apps
    helm:
      parameters:
        - { name: repoURL, value: "$REPO_URL" }
        - { name: revision, value: "$REVISION" }
        - { name: environment, value: "$ENVIRONMENT" }
  syncPolicy:
    automated: { prune: true, selfHeal: true }
    retry: { limit: 5, refresh: true, backoff: { duration: 10s, factor: 2, maxDuration: 2m } }
YAML
echo "done: kubectl -n argocd get applications"

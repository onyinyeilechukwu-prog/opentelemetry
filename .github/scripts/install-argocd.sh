#!/usr/bin/env bash
# Install (or upgrade) Argo CD on the cluster kubectl points at, then give it one environment's
# Applications. Runs after api-access.sh has opened the API server to the runner.
#
# Usage: install-argocd.sh <staging|production>
set -euo pipefail

env_name="$1"
ARGOCD_CHART_VERSION="10.21.2" # Argo CD v3.6.7

echo "Installing Argo CD (chart $ARGOCD_CHART_VERSION)"
helm repo add argo https://argoproj.github.io/argo-helm
helm repo update argo
helm upgrade --install argocd argo/argo-cd \
  --version "$ARGOCD_CHART_VERSION" \
  --namespace argocd --create-namespace \
  --values k8s/argocd/argocd-values.yaml \
  --wait --timeout 10m

echo "Giving Argo CD the $env_name Applications"
kubectl apply -f "k8s/argocd/${env_name}/"
kubectl get applications -n argocd

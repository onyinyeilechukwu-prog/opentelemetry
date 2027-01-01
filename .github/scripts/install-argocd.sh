#!/usr/bin/env bash
# Install (or upgrade) Argo CD on one cluster, then give it that environment's Applications.
#
# Usage: install-argocd.sh <staging|production> <cluster name>
# Needs: AWS credentials (the Terraform apply role), ADMIN_CIDR and AWS_REGION in the environment.
#
# The cluster's API server only accepts connections from ADMIN_CIDR (your IP). This script adds
# the runner's own IP for the install and always removes it again at the end, even if a step fails.
# If the runner is stopped before it can remove it, the next Terraform apply removes it.
set -euo pipefail

env_name="$1"
cluster="$2"
: "${ADMIN_CIDR:?ADMIN_CIDR is not set}"
: "${AWS_REGION:?AWS_REGION is not set}"

ARGOCD_CHART_VERSION="10.21.2" # Argo CD v3.6.7

# Change the addresses allowed to reach the API server, and wait until AWS has applied it
set_allowed() {
  local update_id status
  update_id=$(aws eks update-cluster-config --name "$cluster" \
    --resources-vpc-config "endpointPublicAccess=true,endpointPrivateAccess=true,publicAccessCidrs=$1" \
    --query 'update.id' --output text)
  for _ in $(seq 1 60); do
    status=$(aws eks describe-update --name "$cluster" --update-id "$update_id" \
      --query 'update.status' --output text)
    case "$status" in
      Successful) return 0 ;;
      Failed | Cancelled) echo "The access change ended as: $status"; return 1 ;;
    esac
    sleep 20
  done
  echo "The access change did not finish within 20 minutes"
  return 1
}

remove_runner_ip() {
  echo "Removing the runner's IP from the API server's allowed list"
  set_allowed "$ADMIN_CIDR"
}

runner_ip="$(curl -fsS https://checkip.amazonaws.com)/32"

echo "Adding the runner's IP to the API server's allowed list (this takes a few minutes)"
set_allowed "${ADMIN_CIDR},${runner_ip}"
trap remove_runner_ip EXIT

echo "Connecting kubectl to $cluster"
aws eks update-kubeconfig --name "$cluster" --region "$AWS_REGION"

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

#!/usr/bin/env bash
# Before "terraform destroy": remove what the cluster created in AWS by itself, which Terraform
# does not know about: the shop's load balancer (and its security groups and target groups,
# made by the load balancer controller) and the DNS record (made by ExternalDNS).
# Left behind, they keep costing money, and the VPC cannot be deleted while they are in it.
#
# Usage: remove-cluster-resources.sh <staging|production> <cluster name> <domain>
# Needs: AWS credentials (the Terraform apply role), ADMIN_CIDR and AWS_REGION in the environment.
set -euo pipefail

env_name="$1"
cluster="$2"
domain="$3"
: "${ADMIN_CIDR:?ADMIN_CIDR is not set}"
: "${AWS_REGION:?AWS_REGION is not set}"

if ! aws eks describe-cluster --name "$cluster" >/dev/null 2>&1; then
  echo "Cluster $cluster does not exist: nothing to remove inside it"
  exit 0
fi

# Everything the load balancer controller made for this cluster carries this tag
leftovers() {
  aws resourcegroupstaggingapi get-resources \
    --tag-filters "Key=elbv2.k8s.aws/cluster,Values=${cluster}" \
    --query 'ResourceTagMappingList[].ResourceARN' --output text
}

.github/scripts/api-access.sh open "$cluster"
trap '.github/scripts/api-access.sh close "$cluster"' EXIT

aws eks update-kubeconfig --name "$cluster" --region "$AWS_REGION"

# 1. The shop first. Deleting its Argo CD Application also deletes everything it made, the Ingress
#    included, and stops Argo CD from putting it back. The controllers keep running for now:
#    they are the ones that delete the load balancer and the DNS record.
echo "Deleting the shop (Argo CD Application otel-demo)"
kubectl delete application otel-demo -n argocd --ignore-not-found --wait --timeout=10m
if kubectl get namespace otel-demo >/dev/null 2>&1; then
  kubectl delete ingress --all -n otel-demo --ignore-not-found --wait --timeout=5m
fi

# 2. Wait for the load balancer controller to delete the load balancer and what belongs to it
echo "Waiting for the load balancer to be deleted"
for _ in $(seq 1 30); do
  [ -z "$(leftovers)" ] && break
  sleep 20
done
if [ -n "$(leftovers)" ]; then
  echo "The load balancer controller did not delete these within 10 minutes:"
  leftovers | tr '\t' '\n'
  echo "Stopping before terraform destroy, so nothing is left behind unnoticed"
  exit 1
fi

# 3. Wait for ExternalDNS to delete the DNS record (it checks about every minute)
zone_id=$(aws route53 list-hosted-zones-by-name --dns-name onyinyeilechukwu.com \
  --query 'HostedZones[0].Id' --output text)
echo "Waiting for the DNS record $domain to be deleted"
for _ in $(seq 1 20); do
  records=$(aws route53 list-resource-record-sets --hosted-zone-id "$zone_id" \
    --query "ResourceRecordSets[?Name=='${domain}.' && (Type=='A' || Type=='AAAA')] | length(@)" --output text)
  [ "$records" = "0" ] && break
  sleep 15
done
[ "$records" != "0" ] && echo "Warning: the DNS record $domain is still there; delete it in Route 53"

echo "Done on $env_name: the rest is deleted by terraform destroy"

#!/usr/bin/env bash
# Open or close a cluster's API server to this runner.
#
# Usage: api-access.sh open <cluster>    add the runner's IP to the allowed list
#        api-access.sh close <cluster>   put the allowed list back to ADMIN_CIDR (your IP) only
# Needs: AWS credentials (the Terraform apply role) and ADMIN_CIDR in the environment.
#
# The API server normally accepts only your IP. A workflow job opens it to its own runner's IP
# for the steps that use kubectl or Helm, and closes it again in a step that always runs.
# If a runner is stopped before it can close it, the next Terraform apply closes it.
set -euo pipefail

action="$1"
cluster="$2"
: "${ADMIN_CIDR:?ADMIN_CIDR is not set}"

current() {
  aws eks describe-cluster --name "$cluster" \
    --query 'cluster.resourcesVpcConfig.publicAccessCidrs' --output text
}

# Change the allowed list and wait until AWS has applied it (usually a few minutes).
# AWS allows one change at a time on a cluster: wait until it is ACTIVE, and retry if another
# change starts first ("update in progress").
set_allowed() {
  local update_id="" status
  for attempt in 1 2 3 4 5; do
    aws eks wait cluster-active --name "$cluster"
    if update_id=$(aws eks update-cluster-config --name "$cluster" \
      --resources-vpc-config "endpointPublicAccess=true,endpointPrivateAccess=true,publicAccessCidrs=$1" \
      --query 'update.id' --output text); then
      break
    fi
    echo "Another change is in progress (attempt $attempt of 5), retrying in 60 seconds"
    sleep 60
  done
  [ -n "$update_id" ] || { echo "Could not change the allowed list"; return 1; }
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

case "$action" in
  open)
    runner_ip="$(curl -fsS https://checkip.amazonaws.com)/32"
    if current | tr '\t' '\n' | grep -qx "$runner_ip"; then
      echo "The runner's IP is already allowed"
    else
      echo "Adding the runner's IP to the API server's allowed list"
      set_allowed "${ADMIN_CIDR},${runner_ip}"
    fi
    ;;
  close)
    if [ "$(current)" = "$ADMIN_CIDR" ]; then
      echo "Only your IP is allowed: nothing to close"
    else
      echo "Removing the runner's IP from the API server's allowed list"
      set_allowed "$ADMIN_CIDR"
    fi
    ;;
  *)
    echo "Usage: api-access.sh open|close <cluster>"
    exit 2
    ;;
esac

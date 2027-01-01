#!/usr/bin/env bash
# Write one release's images into a values file: the tag, and for each service tag plus digest.
#
# Usage: pin-images.sh <values file> <tag>
# Needs: AWS credentials that can read the ECR repository, ECR_REPOSITORY in the environment.
#
# A digest (sha256:...) is the fingerprint of an image's exact contents, so Kubernetes runs exactly
# the image that was built and scanned. Promotion runs this again with the same tag, and because
# tags in ECR can never be overwritten, production gets exactly the same digests as staging.
#
# flagd-ui is the exception: the chart runs it inside the flagd pod, where it cannot be given its
# own digest without copying the chart's whole flagd settings. It runs by its tag, which ECR
# keeps locked to one image.
set -euo pipefail

file="$1"
tag="$2"
: "${ECR_REPOSITORY:?ECR_REPOSITORY is not set}"

services=$(python3 .github/scripts/changed-services.py 0 0 --all \
  | python3 -c "import json,sys; print(' '.join(json.load(sys.stdin)))")

yq -i ".default.image.tag = \"${tag}\"" "$file"

for svc in $services; do
  [ "$svc" = "flagd-ui" ] && continue
  digest=$(aws ecr describe-images --repository-name "$ECR_REPOSITORY" \
    --image-ids imageTag="${tag}-${svc}" --query 'imageDetails[0].imageDigest' --output text)
  echo "$svc: ${tag}-${svc}@${digest}"
  yq -i ".components.\"${svc}\".imageOverride.tag = \"${tag}-${svc}@${digest}\"" "$file"
done

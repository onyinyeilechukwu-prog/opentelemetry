#!/usr/bin/env bash
# Pin a release's images in one environment's values file and open the pull request.
#
# Usage: release-pr.sh <staging|production> <tag> <auto|manual>
#   auto:   the pull request merges itself once the required checks pass; waits for the merge
#   manual: you review and merge it yourself
# Needs: GH_TOKEN (the PR_TOKEN secret), AWS credentials that can read ECR, ECR_REPOSITORY.
set -euo pipefail

env_name="$1"
tag="$2"
mode="$3"
values="k8s/otel-demo/values-${env_name}.yaml"
branch="release/${env_name}-${tag}"

.github/scripts/pin-images.sh "$values" "$tag"
if git diff --quiet -- "$values"; then
  echo "$env_name already runs $tag: nothing to change"
  exit 0
fi

git config user.name "opentelemetry-release"
git config user.email "opentelemetry-release@users.noreply.github.com"
git switch -C "$branch"
git commit -m "${env_name}: deploy ${tag}" -- "$values"
# --force: a re-run replaces its own branch instead of failing
git push --force -u origin "$branch"

if [ "$(gh pr view "$branch" --json state -q .state 2>/dev/null)" != "OPEN" ]; then
  if [ "$mode" = "auto" ]; then
    body="Pins ${env_name} to the images of \`${tag}\` (tag and digest), built and scanned by run ${GITHUB_RUN_ID:-}. Merges itself once the required checks pass; Argo CD then deploys it."
  else
    body="Staging runs \`${tag}\` and passed the checks. Merge this pull request to run exactly the same images (same digests) in ${env_name}; Argo CD then deploys it. To roll back later, revert this pull request."
  fi
  gh pr create --base main --head "$branch" --title "${env_name}: deploy ${tag}" --body "$body"
fi

[ "$mode" = "auto" ] || { echo "Pull request open: review and merge it"; exit 0; }

# Fails if no checks are required on main (the ruleset), rather than merging unchecked
gh pr merge "$branch" --auto --squash --delete-branch
for _ in $(seq 1 60); do
  state=$(gh pr view "$branch" --json state -q .state)
  [ "$state" = "MERGED" ] && { echo "Merged"; exit 0; }
  [ "$state" = "CLOSED" ] && { echo "The pull request was closed without merging"; exit 1; }
  echo "Waiting for the checks and the merge ($state)"
  sleep 30
done
echo "The pull request did not merge within 30 minutes: look at its checks"
exit 1

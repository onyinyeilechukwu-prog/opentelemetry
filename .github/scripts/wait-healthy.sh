#!/usr/bin/env bash
# Wait until Argo CD has deployed the latest commit on main and reports the shop Synced and Healthy.
# Healthy means every Deployment has finished rolling out and its pods pass their readiness probes.
#
# Usage: wait-healthy.sh <Argo CD Application name>
set -euo pipefail

app="$1"

# Ask Argo CD to look at Git now, instead of at its next check (about every 3 minutes)
kubectl -n argocd annotate application "$app" argocd.argoproj.io/refresh=normal --overwrite >/dev/null

for _ in $(seq 1 60); do
  main_sha=$(git ls-remote origin refs/heads/main | cut -f1)
  revisions=$(kubectl -n argocd get application "$app" -o jsonpath='{.status.sync.revisions}')
  sync=$(kubectl -n argocd get application "$app" -o jsonpath='{.status.sync.status}')
  health=$(kubectl -n argocd get application "$app" -o jsonpath='{.status.health.status}')
  echo "$app: $sync, $health (main is ${main_sha:0:12})"
  if [[ "$revisions" == *"$main_sha"* ]] && [ "$sync" = "Synced" ] && [ "$health" = "Healthy" ]; then
    echo "$app is running main and is healthy"
    exit 0
  fi
  sleep 15
done

echo "$app was not Synced and Healthy within 15 minutes. Pods that are not ready:"
kubectl get pods -n otel-demo | grep -v -E ' ([0-9]+)/\1 +Running|Completed' || true
exit 1

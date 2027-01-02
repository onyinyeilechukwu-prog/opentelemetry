#!/usr/bin/env bash
# Copy Grafana's secrets from GitHub (production environment secrets) into a Kubernetes Secret,
# so no password or email address is ever written in a file in the repo.
#
# Usage: grafana-secrets.sh        (kubectl must already point at the production cluster)
# Needs: GRAFANA_ADMIN_PASSWORD, SMTP_USER, SMTP_PASSWORD, ALERT_EMAIL in the environment.
set -euo pipefail

: "${GRAFANA_ADMIN_PASSWORD:?GRAFANA_ADMIN_PASSWORD is not set}"
: "${SMTP_USER:?SMTP_USER is not set}"
: "${SMTP_PASSWORD:?SMTP_PASSWORD is not set}"
: "${ALERT_EMAIL:?ALERT_EMAIL is not set}"

# The namespace may not exist yet on a brand-new cluster (Argo CD creates it a little later)
kubectl create namespace otel-demo --dry-run=client -o yaml | kubectl apply -f - >/dev/null

# Build the Secret locally and apply it; nothing is printed except "created", "configured" or "unchanged"
result=$(kubectl create secret generic grafana-secrets -n otel-demo \
  --from-literal=admin-user=admin \
  --from-literal=admin-password="$GRAFANA_ADMIN_PASSWORD" \
  --from-literal=smtp-user="$SMTP_USER" \
  --from-literal=smtp-password="$SMTP_PASSWORD" \
  --from-literal=alert-email="$ALERT_EMAIL" \
  --dry-run=client -o yaml | kubectl apply -f -)
echo "$result"

# Grafana only reads the Secret when it starts: restart it if a value changed
if [[ "$result" == *configured* ]] && kubectl get deployment grafana -n otel-demo >/dev/null 2>&1; then
  echo "A value changed: restarting Grafana"
  kubectl rollout restart deployment grafana -n otel-demo
fi

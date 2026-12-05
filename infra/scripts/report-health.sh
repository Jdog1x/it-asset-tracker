#!/bin/bash
# Run every minute by a systemd timer. Publishes 1 (healthy) or 0 for /health and
# /health/db as CloudWatch custom metrics; alarms fire on 0 or on missing data.
# (A cheap substitute for a load balancer health check, which this stack doesn't have.)
set -uo pipefail
source /etc/it-asset-tracker/config

check() {
  local code
  code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "http://localhost:8000$1" || true)
  [[ $code == 200 ]] && echo 1 || echo 0
}

metric_data=$(jq -n \
  --arg env "$ENVIRONMENT" \
  --argjson app "$(check /health)" \
  --argjson db "$(check /health/db)" \
  '[
    {MetricName: "HealthOK",   Value: $app, Unit: "Count", Dimensions: [{Name: "Environment", Value: $env}]},
    {MetricName: "HealthDbOK", Value: $db,  Unit: "Count", Dimensions: [{Name: "Environment", Value: $env}]}
  ]')

aws cloudwatch put-metric-data --region "$REGION" --namespace "$METRIC_NAMESPACE" --metric-data "$metric_data"

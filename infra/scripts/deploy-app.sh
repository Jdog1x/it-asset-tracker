#!/bin/bash
# Deploy one image tag from ECR to this instance:
#   pull -> refresh DB credentials from Secrets Manager -> restart container -> verify /health/db
# If the new version fails its health check, the previous version is restarted automatically.
#
# Usage: deploy-app.sh <git-sha>     deploy a specific image (what CI and rollbacks use)
#        deploy-app.sh --latest      deploy the most recently pushed image (used at first boot)
#        deploy-app.sh --current     redeploy the running tag (e.g. to pick up a rotated DB password)
set -euo pipefail

source /etc/it-asset-tracker/config
STATE_DIR=/var/lib/it-asset-tracker
CONTAINER=api

log() { echo "[deploy] $*"; }

ecr_login() {
  aws ecr get-login-password --region "$REGION" \
    | docker login --username AWS --password-stdin "${REPO_URL%%/*}" >/dev/null
}

resolve_latest() {
  aws ecr describe-images --region "$REGION" --repository-name "${REPO_URL#*/}" \
    --query 'sort_by(imageDetails[?imageTags], &imagePushedAt)[-1].imageTags[0]' --output text
}

# The password is read fresh on every deploy, so a rotated password is picked up
# by simply redeploying the current tag.
write_env_file() {
  local secret
  secret=$(aws secretsmanager get-secret-value --region "$REGION" --secret-id "$SECRET_ID" \
    --query SecretString --output text)
  umask 077
  {
    echo "POSTGRES_USER=$(jq -r .username <<<"$secret")"
    echo "POSTGRES_PASSWORD=$(jq -r .password <<<"$secret")"
    echo "POSTGRES_DB=$DB_NAME"
    echo "DB_HOST=$DB_HOST"
    echo "DB_PORT=$DB_PORT"
  } >"$STATE_DIR/app.env.tmp"
  mv "$STATE_DIR/app.env.tmp" "$STATE_DIR/app.env"
}

start_container() {
  local tag=$1
  docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
  docker run -d --name "$CONTAINER" --restart unless-stopped \
    -p 80:8000 -p 8000:8000 \
    --env-file "$STATE_DIR/app.env" \
    --log-driver awslogs \
    --log-opt awslogs-region="$REGION" \
    --log-opt awslogs-group="$LOG_GROUP" \
    --log-opt awslogs-stream="api-$tag-$(date +%s)" \
    "$REPO_URL:$tag" >/dev/null
}

healthy() {
  for _ in $(seq 1 30); do
    if curl -fsS --max-time 3 http://localhost:8000/health/db >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  return 1
}

TAG=${1:?usage: deploy-app.sh <git-sha> | --latest | --current}
if [[ $TAG == --current ]]; then
  TAG=$(cat "$STATE_DIR/current_tag" 2>/dev/null || true)
  [[ -n $TAG ]] || { log "Nothing deployed yet; nothing to redeploy."; exit 1; }
elif [[ $TAG == --latest ]]; then
  TAG=$(resolve_latest)
  if [[ -z $TAG || $TAG == None ]]; then
    log "No images in ECR yet; nothing to deploy. CI will deploy on the next push to main."
    exit 0
  fi
fi
if ! [[ $TAG =~ ^[0-9a-f]{7,40}$ ]]; then
  log "Refusing tag '$TAG' (expected a git commit SHA)"
  exit 2
fi

CURRENT=$(cat "$STATE_DIR/current_tag" 2>/dev/null || true)

ecr_login
log "Pulling $REPO_URL:$TAG"
docker pull --quiet "$REPO_URL:$TAG" >/dev/null
write_env_file

log "Starting $TAG (previously: ${CURRENT:-none})"
start_container "$TAG"

if healthy; then
  if [[ -n $CURRENT && $CURRENT != "$TAG" ]]; then
    echo "$CURRENT" >"$STATE_DIR/previous_tag"
  fi
  echo "$TAG" >"$STATE_DIR/current_tag"
  docker image prune -af --filter "until=168h" >/dev/null || true
  log "OK: $TAG is serving and /health/db returns 200"
  exit 0
fi

log "FAILED: $TAG did not pass /health/db within 60s. Last container logs:"
docker logs --tail 50 "$CONTAINER" 2>&1 || true
if [[ -n $CURRENT && $CURRENT != "$TAG" ]]; then
  log "Rolling back to $CURRENT"
  start_container "$CURRENT"
  if healthy; then log "Rollback to $CURRENT is healthy"; else log "Rollback to $CURRENT is ALSO unhealthy"; fi
fi
exit 1

#!/usr/bin/env bash
set -eu

# ===== CONFIG =====
NETWORK_NAME="app-network"
MINIO_CONTAINER="minio"
APP_CONTAINER="data-app"
MINIO_IMAGE="minio/minio:latest"
APP_IMAGE="data-app:latest"
MINIO_VOLUME="minio_data"
MINIO_PORT_API=9000
MINIO_PORT_UI=9001
APP_PORT=8080
SECRETS_DIR="./secrets"

# ===== FUNCTIONS =====

log() { printf "\033[1;34m[INFO]\033[0m %s\n" "$*"; }
error() { printf "\033[1;31m[ERROR]\033[0m %s\n" "$*" >&2; exit 1; }

check_dependency() {
  command -v "$1" >/dev/null 2>&1 || error "Missing dependency: $1"
}

wait_for_health() {
  local container="$1"
  local endpoint="$2"
  local retries=15
  local delay=5

  log "Waiting for $container to become healthy..."
  for i in $(seq 1 $retries); do
    if docker exec "$container" curl -sf "$endpoint" >/dev/null 2>&1; then
      log "$container is healthy!"
      return 0
    fi
    sleep "$delay"
  done
  error "$container did not become healthy in time."
}

# ===== CHECK DEPENDENCIES =====
check_dependency docker
check_dependency curl

# ===== PREPARE ENV =====
log "Creating Docker network ($NETWORK_NAME) if not exists..."
docker network inspect "$NETWORK_NAME" >/dev/null 2>&1 || docker network create "$NETWORK_NAME"

log "Creating Docker volume ($MINIO_VOLUME) if not exists..."
docker volume inspect "$MINIO_VOLUME" >/dev/null 2>&1 || docker volume create "$MINIO_VOLUME"

# ===== BUILD APP IMAGE =====
log "Building application image..."
docker build -t "$APP_IMAGE" .

# ===== RUN MINIO =====
log "Starting MinIO container..."
docker rm -f "$MINIO_CONTAINER" >/dev/null 2>&1 || true

docker run -d \
  --name "$MINIO_CONTAINER" \
  --network "$NETWORK_NAME" \
  -p "$MINIO_PORT_API:9000" \
  -p "$MINIO_PORT_UI:9001" \
  -v "$MINIO_VOLUME:/data" \
  -v "$(pwd)/$SECRETS_DIR/minio_user.txt:/run/secrets/minio_user:ro" \
  -v "$(pwd)/$SECRETS_DIR/minio_password.txt:/run/secrets/minio_password:ro" \
  -e "MINIO_ROOT_USER_FILE=/run/secrets/minio_user" \
  -e "MINIO_ROOT_PASSWORD_FILE=/run/secrets/minio_password" \
  "$MINIO_IMAGE" server /data --console-address ":9001"

# ===== WAIT FOR MINIO HEALTH =====
wait_for_health "$MINIO_CONTAINER" "http://localhost:9000/minio/health/live"

# ===== RUN APP =====
log "Starting data-app container..."
docker rm -f "$APP_CONTAINER" >/dev/null 2>&1 || true

docker run -d \
  --name "$APP_CONTAINER" \
  --network "$NETWORK_NAME" \
  -p "$APP_PORT:8080" \
  -v "$(pwd)/$SECRETS_DIR/minio_user.txt:/run/secrets/minio_user:ro" \
  -v "$(pwd)/$SECRETS_DIR/minio_password.txt:/run/secrets/minio_password:ro" \
  -e "MINIO_ENDPOINT=${MINIO_CONTAINER}:9000" \
  -e "MINIO_ACCESS_KEY_FILE=/run/secrets/minio_user" \
  -e "MINIO_SECRET_KEY_FILE=/run/secrets/minio_password" \
  "$APP_IMAGE"

# ===== HEALTH CHECK APP =====
wait_for_health "$APP_CONTAINER" "http://localhost:8080/health"

# ===== DONE =====
log "✅ Deployment successful!"
log "Flask app running at: http://localhost:${APP_PORT}"
log "MinIO console available at: http://localhost:${MINIO_PORT_UI}"

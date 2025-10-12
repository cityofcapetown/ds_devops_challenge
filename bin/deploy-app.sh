#!/usr/bin/env bash
set -eu

# ===== CONFIG =====
NETWORK_NAME="app-network"
MINIO_CONTAINER="minio"
APP_CONTAINER="flask-minio-app"
MINIO_IMAGE="minio/minio:latest"
APP_IMAGE="flask-minio-app:latest"
MINIO_VOLUME="minio_data"
MINIO_PORT_API=9000
MINIO_PORT_UI=9001
APP_PORT=5000
SECRETS_DIR="./secrets"

# ===== FUNCTIONS =====
log() { printf "\033[1;34m[INFO]\033[0m %s\n" "$*"; }
error() { printf "\033[1;31m[ERROR]\033[0m %s\n" "$*" >&2; exit 1; }

check_dependency() {
  command -v "$1" >/dev/null 2>&1 || error "Missing dependency: $1"
}

wait_for_health() {
  local url="$1"
  local retries=${2:-15}
  local delay=${3:-5}
  log "Waiting for service at $url to become healthy..."
  for i in $(seq 1 $retries); do
    if curl -sf "$url" >/dev/null 2>&1; then
      log "$url is healthy!"
      return 0
    fi
    log "Retrying $url ($i/$retries)..."
    sleep "$delay"
  done
  error "Service at $url did not become healthy in time."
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

# Wait for MinIO API to be ready inside the Docker network
wait_for_health "http://localhost:${MINIO_PORT_API}/minio/health/live" 30 3

# ===== RUN FLASK APP =====
log "Starting Flask app container..."
docker rm -f "$APP_CONTAINER" >/dev/null 2>&1 || true

docker run -d \
  --name "$APP_CONTAINER" \
  --network "$NETWORK_NAME" \
  -p "$APP_PORT:5000" \
  -v "$(pwd)/$SECRETS_DIR/minio_user.txt:/run/secrets/minio_user:ro" \
  -v "$(pwd)/$SECRETS_DIR/minio_password.txt:/run/secrets/minio_password:ro" \
  -e "MINIO_ENDPOINT=http://${MINIO_CONTAINER}:9000" \
  "$APP_IMAGE"

# Wait for Flask health
wait_for_health "http://localhost:${APP_PORT}/health" 20 3
wait_for_health "http://localhost:${APP_PORT}/storage/health" 20 3

log " Deployment successful!"
log "Flask app running at: http://localhost:${APP_PORT}"
log "MinIO console available at: http://localhost:${MINIO_PORT_UI}"

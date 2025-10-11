#!/bin/bash

set -euo pipefail


# Configuration

NETWORK_NAME="analytics-net"
MINIO_CONTAINER="minio"
DATA_APP_CONTAINER="myapp"
MINIO_VOLUME="minio-data"
DATA_APP_IMAGE="dockerfile:latest"

# Environment variables (matching values in app.py)

MINIO_ENDPOINT="${MINIO_ENDPOINT:-minio:9000}"
MINIO_ACCESS_KEY="${MINIO_ACCESS_KEY:-minioadmin}"
MINIO_SECRET_KEY="${MINIO_SECRET_KEY:-minioadmin}"
BUCKET_NAME="${BUCKET_NAME:-analytics-data}"

# Ports

DATA_APP_PORT="${DATA_APP_PORT:-8000}"
MINIO_API_PORT="${MINIO_API_PORT:-9000}"
MINIO_CONSOLE_PORT="${MINIO_CONSOLE_PORT:-9001}"


# Helper functions

function log() {
    echo "[`date '+%Y-%m-%d %H:%M:%S'`] $*"
}

function check_container_health() {
    local container=$1
    local url=$2
    local retries=20
    local wait=3

    for i in $(seq 1 $retries); do
        if curl -f "$url" >/dev/null 2>&1; then
            log "$container is healthy."
            return 0
        else
            log "Waiting for $container to become healthy... ($i/$retries)"
            sleep $wait
        fi
    done
    log "ERROR: $container did not become healthy after $((retries*wait)) seconds."
    exit 1
}

# Create Network

if ! docker network ls --format '{{.Name}}' | grep -q "^${NETWORK_NAME}$"; then
    log "Creating Docker network: $NETWORK_NAME"
    docker network create "$NETWORK_NAME"
else
    log "Docker network $NETWORK_NAME already exists"
fi


# Create MinIO persistent volume

if ! docker volume ls --format '{{.Name}}' | grep -q "^${MINIO_VOLUME}$"; then
    log "Creating Docker volume for MinIO: $MINIO_VOLUME"
    docker volume create "$MINIO_VOLUME"
else
    log "Docker volume $MINIO_VOLUME already exists"
fi

# Start MinIO container

if ! docker ps -a --format '{{.Names}}' | grep -q "^${MINIO_CONTAINER}$"; then
    log "Starting MinIO container..."
    docker run -d \
        --name "$MINIO_CONTAINER" \
        --network "$NETWORK_NAME" \
        -p "$MINIO_API_PORT":9000 \
        -p "$MINIO_CONSOLE_PORT":9001 \
        -e MINIO_ROOT_USER="$MINIO_ACCESS_KEY" \
        -e MINIO_ROOT_PASSWORD="$MINIO_SECRET_KEY" \
        -v "$MINIO_VOLUME":/data \
        minio/minio server /data --console-address ":9001"
else
    log "MinIO container already exists, starting if stopped..."
    docker start "$MINIO_CONTAINER"
fi


# Build myapp image from Dockerfile

log "Building myapp Docker image from Dockerfile..."
docker build --pull -t "$DATA_APP_IMAGE" -f Dockerfile .


# Start myapp container

if ! docker ps -a --format '{{.Names}}' | grep -q "^${DATA_APP_CONTAINER}$"; then
    log "Starting myapp container..."
    docker run -d \
        --name "$DATA_APP_CONTAINER" \
        --network "$NETWORK_NAME" \
        -p "$DATA_APP_PORT":8000 \
        -e MINIO_ENDPOINT="$MINIO_ENDPOINT" \
        -e MINIO_ACCESS_KEY="$MINIO_ACCESS_KEY" \
        -e MINIO_SECRET_KEY="$MINIO_SECRET_KEY" \
        -e BUCKET_NAME="$BUCKET_NAME" \
        "$DATA_APP_IMAGE"
else
    log "myapp container already exists, starting if stopped..."
    docker start "$DATA_APP_CONTAINER"
fi


# Verify Health

log "Verifying health of services..."
check_container_health "$MINIO_CONTAINER" "http://localhost:$MINIO_API_PORT/minio/health/live"
check_container_health "$DATA_APP_CONTAINER" "http://localhost:$DATA_APP_PORT/health"
check_container_health "$DATA_APP_CONTAINER" "http://localhost:$DATA_APP_PORT/storage/health"

log "All services are running and healthy"
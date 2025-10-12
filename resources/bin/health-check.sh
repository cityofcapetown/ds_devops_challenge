#!/bin/bash

set -euo pipefail

# Logging
log() { echo "[`date '+%Y-%m-%d %H:%M:%S'`] $*"; }

# Configuration for health checks
MINIO_API_PORT="${MINIO_API_PORT:-9000}"
DATA_APP_PORT="${DATA_APP_PORT:-8000}"

check_health() {
    local name=$1
    local url=$2
    local retries=20
    local wait=3
    for i in $(seq 1 $retries); do
        if curl -fs "$url" >/dev/null 2>&1; then
            log "$name is healthy."
            return 0
        fi
        log "Waiting for $name to become healthy... ($i/$retries)"
        sleep $wait
    done
    log "$name did not become healthy after $((retries*wait)) seconds."
    return 1
}

check_health "MinIO" "http://localhost:$MINIO_API_PORT/minio/health/live"
check_health "MyApp" "http://localhost:$DATA_APP_PORT/health"
check_health "Storage" "http://localhost:$DATA_APP_PORT/storage/health"

log "All services are running and healthy."

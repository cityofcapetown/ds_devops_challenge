#!/usr/bin/env bash
set -euo pipefail

APP_CONTAINER="flask-minio-app"
APP_URL="http://localhost:5000"
TEST_FILE="health_test.json"

log() { echo -e "\033[1;34m[HEALTH]\033[0m $*"; }
error() { echo -e "\033[1;31m[ERROR]\033[0m $*" >&2; exit 1; }

# Check that containers are running
log "Checking running containers..."
for c in minio "$APP_CONTAINER"; do
  if ! docker ps --format '{{.Names}}' | grep -q "^${c}$"; then
    error "Container ${c} is not running."
  fi
done
log "Containers are running."

# Check Flask health
log "Checking Flask app health..."
if ! curl -sf "${APP_URL}/health" >/dev/null; then
  error "Flask app health check failed."
fi
log "Flask app is healthy."

# Check MinIO connectivity via /storage/health
log "Checking MinIO connectivity..."
if ! curl -sf "${APP_URL}/storage/health" | grep -q '"status":"healthy"'; then
  error "Flask app cannot connect to MinIO."
fi
log "MinIO connection verified."

# Upload sample data
log "Uploading test data..."
curl -sf -X POST "${APP_URL}/data" -H "Content-Type: application/json" -d '{"test":"health-check"}' >/dev/null || error "Upload failed."

# List data to verify
log "Verifying uploaded data..."
if ! curl -sf "${APP_URL}/data" | grep -q '"filename":"data_'; then
  error "Uploaded data not found in bucket."
fi
log "Data upload and verification succeeded."

log "✅ Health check passed."
exit 0

#!/usr/bin/env bash
set -euo pipefail

APP_CONTAINER="data-app"
APP_URL="http://localhost:5000"
TEST_FILE="health_test.json"

log() { echo -e "\033[1;34m[HEALTH]\033[0m $*"; }
warn() { echo -e "\033[1;33m[WARN]\033[0m $*"; }
error() { echo -e "\033[1;31m[ERROR]\033[0m $*" >&2; exit 1; }

# ================== CONTAINER CHECK ==================
log "Checking running containers..."
for c in minio "$APP_CONTAINER"; do
  if ! docker ps --format '{{.Names}}' | grep -q "^${c}$"; then
    error "Container ${c} is not running."
  fi
done
log "All required containers are running."

# ================== FLASK HEALTH CHECK ==================
log "Checking Flask app health..."
if ! curl -sf "${APP_URL}/health" >/dev/null; then
  error "Flask app health check failed."
fi
log "Flask app is healthy."

# ================== MINIO CONNECTIVITY CHECK ==================
log "Checking MinIO connectivity via Flask app..."
if ! curl -sf "${APP_URL}/storage/health" | grep -q '"status":"healthy"'; then
  error "Flask app cannot connect to MinIO."
fi
log "MinIO connection verified."

# ================== UPLOAD TEST DATA ==================
log "Uploading test data to verify MinIO..."
UPLOAD_RESPONSE=$(curl -sf -X POST "${APP_URL}/data" \
  -H "Content-Type: application/json" \
  -d '{"health_check":"ok"}') || error "Upload failed."

FILENAME=$(echo "$UPLOAD_RESPONSE" | python3 -c "import sys, json; print(json.load(sys.stdin)['filename'])" 2>/dev/null || true)
if [[ -z "$FILENAME" ]]; then
  error "Failed to retrieve uploaded filename from response."
fi
log "Test data uploaded as: $FILENAME"

# ================== VERIFY UPLOAD ==================
log "Verifying uploaded test data..."
LIST_RESPONSE=$(curl -sf "${APP_URL}/data")
if ! echo "$LIST_RESPONSE" | grep -q "\"filename\":\"$FILENAME\""; then
  error "Uploaded test data not found in bucket."
fi
log "Uploaded test data verified successfully."

# ================== CLEANUP TEST DATA ==================
log "Cleaning up test data..."
curl -sf -X DELETE "${APP_URL}/data/$FILENAME" >/dev/null || warn "Failed to delete test data. Manual cleanup may be required."

log "Health check passed successfully."
exit 0

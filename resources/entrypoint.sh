#!/usr/bin/env bash
set -e

# Read secrets
MINIO_ACCESS_KEY=$(cat /run/secrets/minio_user)
MINIO_SECRET_KEY=$(cat /run/secrets/minio_password)

export MINIO_ACCESS_KEY
export MINIO_SECRET_KEY

# Wait until MinIO is reachable
MAX_RETRIES=30
RETRY_DELAY=3

echo "[INFO] Waiting for MinIO at $MINIO_ENDPOINT..."
for i in $(seq 1 $MAX_RETRIES); do
    if curl -sf "$MINIO_ENDPOINT/minio/health/live" >/dev/null 2>&1; then
        echo "[INFO] MinIO is up!"
        break
    fi
    echo "[INFO] MinIO not ready yet, retrying $i/$MAX_RETRIES..."
    sleep $RETRY_DELAY
done

# Start Flask app with Gunicorn
exec gunicorn --bind 0.0.0.0:5000 flask_app:app --workers=3 --threads=2 --timeout=120

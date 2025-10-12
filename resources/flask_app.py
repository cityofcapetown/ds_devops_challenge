"""
Data Analytics Hub - S3 Data Service
A Flask application that interacts with Minio (S3-compatible storage)
"""

import os
import json
import time
from datetime import datetime
from flask import Flask, jsonify, request
import boto3
from botocore.exceptions import ClientError, EndpointConnectionError

app = Flask(__name__)

# ---------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------
MINIO_ENDPOINT = os.getenv("MINIO_ENDPOINT", "minio:9000")
BUCKET_NAME = os.getenv("BUCKET_NAME", "analytics-data")
REGION = os.getenv("MINIO_REGION", "us-east-1")
MAX_RETRIES = int(os.getenv("MINIO_CONNECT_RETRIES", 10))
RETRY_DELAY = int(os.getenv("MINIO_CONNECT_DELAY", 3))  # seconds

# Read credentials from environment or secret files
def read_secret(env_var, file_var, default):
    val = os.getenv(env_var)
    file_path = os.getenv(file_var)
    if not val and file_path and os.path.exists(file_path):
        with open(file_path) as f:
            val = f.read().strip()
    return val or default

MINIO_ACCESS_KEY = read_secret("MINIO_ACCESS_KEY", "MINIO_ACCESS_KEY_FILE", "minioadmin")
MINIO_SECRET_KEY = read_secret("MINIO_SECRET_KEY", "MINIO_SECRET_KEY_FILE", "minioadmin")

s3_client = None

# ---------------------------------------------------------------------
# Functions
# ---------------------------------------------------------------------
def init_s3_client():
    """Initialize S3 client with retries until MinIO is reachable."""
    global s3_client
    for attempt in range(1, MAX_RETRIES + 1):
        try:
            s3_client = boto3.client(
                "s3",
                endpoint_url=f"http://{MINIO_ENDPOINT}",
                aws_access_key_id=MINIO_ACCESS_KEY,
                aws_secret_access_key=MINIO_SECRET_KEY,
                region_name=REGION,
            )
            # Test connection
            s3_client.list_buckets()
            print(f"[INFO] Connected to MinIO at {MINIO_ENDPOINT}")
            return
        except EndpointConnectionError:
            print(f"[WARN] MinIO not reachable, retrying {attempt}/{MAX_RETRIES} in {RETRY_DELAY}s...")
            time.sleep(RETRY_DELAY)
        except ClientError as e:
            print(f"[WARN] MinIO client error: {e}, retrying {attempt}/{MAX_RETRIES}...")
            time.sleep(RETRY_DELAY)
    s3_client = None
    print(f"[ERROR] Could not connect to MinIO at {MINIO_ENDPOINT} after {MAX_RETRIES} attempts.")

def ensure_bucket_exists():
    """Ensure the analytics bucket exists (only called once at startup)."""
    if s3_client is None:
        print("[WARN] No S3 client available — skipping bucket check.")
        return
    try:
        s3_client.head_bucket(Bucket=BUCKET_NAME)
    except ClientError:
        s3_client.create_bucket(Bucket=BUCKET_NAME)
        print(f"[INFO] Created bucket: {BUCKET_NAME}")

# ---------------------------------------------------------------------
# Routes
# ---------------------------------------------------------------------
@app.route("/health", methods=["GET"])
def health_check():
    return jsonify({
        "status": "healthy",
        "timestamp": datetime.utcnow().isoformat(),
        "service": "data-analytics-service"
    }), 200

@app.route("/storage/health", methods=["GET"])
def storage_health():
    if s3_client is None:
        return jsonify({"status": "unhealthy", "error": "s3_client_not_initialized"}), 503
    try:
        s3_client.list_buckets()
        return jsonify({
            "status": "healthy",
            "storage": "connected",
            "endpoint": MINIO_ENDPOINT
        }), 200
    except Exception as e:
        return jsonify({"status": "unhealthy", "error": str(e)}), 503

@app.route("/data", methods=["POST"])
def upload_data():
    if s3_client is None:
        return jsonify({"error": "S3 client not initialized"}), 503
    data = request.get_json()
    if not data:
        return jsonify({"error": "No data provided"}), 400
    filename = f"data_{datetime.utcnow().strftime('%Y%m%d_%H%M%S')}.json"
    try:
        s3_client.put_object(
            Bucket=BUCKET_NAME,
            Key=filename,
            Body=json.dumps(data),
            ContentType="application/json",
        )
        return jsonify({"message": "Data uploaded successfully", "filename": filename, "bucket": BUCKET_NAME}), 201
    except ClientError as e:
        return jsonify({"error": str(e)}), 500

@app.route("/data", methods=["GET"])
def list_data():
    if s3_client is None:
        return jsonify({"error": "S3 client not initialized"}), 503
    try:
        response = s3_client.list_objects_v2(Bucket=BUCKET_NAME)
        files = [{"filename": obj["Key"], "size": obj["Size"], "last_modified": obj["LastModified"].isoformat()}
                 for obj in response.get("Contents", [])]
        return jsonify({"bucket": BUCKET_NAME, "count": len(files), "files": files}), 200
    except Exception as e:
        return jsonify({"error": str(e)}), 500

@app.route("/data/<filename>", methods=["GET"])
def get_data(filename):
    if s3_client is None:
        return jsonify({"error": "S3 client not initialized"}), 503
    try:
        response = s3_client.get_object(Bucket=BUCKET_NAME, Key=filename)
        data = json.loads(response["Body"].read().decode("utf-8"))
        return jsonify({"filename": filename, "data": data}), 200
    except ClientError as e:
        if e.response["Error"]["Code"] == "NoSuchKey":
            return jsonify({"error": "File not found"}), 404
        return jsonify({"error": str(e)}), 500

@app.route("/data/<filename>", methods=["DELETE"])
def delete_data(filename):
    if s3_client is None:
        return jsonify({"error": "S3 client not initialized"}), 503
    try:
        s3_client.delete_object(Bucket=BUCKET_NAME, Key=filename)
        return jsonify({"message": "File deleted successfully", "filename": filename}), 200
    except Exception as e:
        return jsonify({"error": str(e)}), 500

@app.route("/", methods=["GET"])
def index():
    return jsonify({
        "service": "Data Analytics Hub - S3 Data Service",
        "version": "1.0.0",
        "endpoints": {
            "health": "/health",
            "storage_health": "/storage/health",
            "upload_data": "POST /data",
            "list_data": "GET /data",
            "get_data": "GET /data/<filename>",
            "delete_data": "DELETE /data/<filename>"
        }
    }), 200

# ---------------------------------------------------------------------
# Startup
# ---------------------------------------------------------------------
if __name__ == "__main__":
    # init_s3_client()
    # ensure_bucket_exists()
    app.run(host="0.0.0.0", port=5000, debug=False)

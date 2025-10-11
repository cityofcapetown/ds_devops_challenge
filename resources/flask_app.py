"""
Data Analytics Hub - S3 Data Service
A Flask application that interacts with Minio (S3-compatible storage)
"""

import os
import json
from datetime import datetime
from flask import Flask, jsonify, request
import boto3
from botocore.exceptions import ClientError, EndpointConnectionError

app = Flask(__name__)

# ---------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------
MINIO_ENDPOINT = os.getenv("MINIO_ENDPOINT", "minio:9000")
MINIO_ACCESS_KEY = os.getenv("MINIO_ACCESS_KEY", "minioadmin")
MINIO_SECRET_KEY = os.getenv("MINIO_SECRET_KEY", "minioadmin")
BUCKET_NAME = os.getenv("BUCKET_NAME", "analytics-data")
REGION = os.getenv("MINIO_REGION", "us-east-1")

# ---------------------------------------------------------------------
# Optimized S3 Client (Singleton)
# ---------------------------------------------------------------------
# Create and reuse a single client instance for all requests
try:
    s3_client = boto3.client(
        "s3",
        endpoint_url=f"http://{MINIO_ENDPOINT}",
        aws_access_key_id=MINIO_ACCESS_KEY,
        aws_secret_access_key=MINIO_SECRET_KEY,
        region_name=REGION,
    )
except Exception as e:
    s3_client = None
    print(f"[ERROR] Failed to initialize S3 client: {e}")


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
    """Basic health check for container orchestration."""
    return jsonify({
        "status": "healthy",
        "timestamp": datetime.utcnow().isoformat(),
        "service": "data-analytics-service"
    }), 200


@app.route("/storage/health", methods=["GET"])
def storage_health():
    """Check Minio/S3 connectivity."""
    if s3_client is None:
        return jsonify({"status": "unhealthy", "error": "s3_client_not_initialized"}), 503

    try:
        s3_client.list_buckets()
        return jsonify({
            "status": "healthy",
            "storage": "connected",
            "endpoint": MINIO_ENDPOINT
        }), 200
    except EndpointConnectionError as e:
        return jsonify({"status": "unhealthy", "error": str(e)}), 503
    except Exception as e:
        return jsonify({"status": "unhealthy", "error": str(e)}), 503


@app.route("/data", methods=["POST"])
def upload_data():
    """Upload JSON data to S3."""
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
        return jsonify({
            "message": "Data uploaded successfully",
            "filename": filename,
            "bucket": BUCKET_NAME
        }), 201

    except ClientError as e:
        return jsonify({"error": str(e)}), 500


@app.route("/data", methods=["GET"])
def list_data():
    """List all objects in the S3 bucket."""
    if s3_client is None:
        return jsonify({"error": "S3 client not initialized"}), 503

    try:
        response = s3_client.list_objects_v2(Bucket=BUCKET_NAME)
        files = [
            {
                "filename": obj["Key"],
                "size": obj["Size"],
                "last_modified": obj["LastModified"].isoformat(),
            }
            for obj in response.get("Contents", [])
        ]
        return jsonify({"bucket": BUCKET_NAME, "count": len(files), "files": files}), 200

    except Exception as e:
        return jsonify({"error": str(e)}), 500


@app.route("/data/<filename>", methods=["GET"])
def get_data(filename):
    """Download and return the contents of a specific file."""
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
    """Delete a specific file from S3."""
    if s3_client is None:
        return jsonify({"error": "S3 client not initialized"}), 503

    try:
        s3_client.delete_object(Bucket=BUCKET_NAME, Key=filename)
        return jsonify({"message": "File deleted successfully", "filename": filename}), 200
    except Exception as e:
        return jsonify({"error": str(e)}), 500


@app.route("/", methods=["GET"])
def index():
    """Root endpoint with API documentation."""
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
    try:
        ensure_bucket_exists()
    except Exception as e:
        print(f"[WARN] Could not ensure bucket exists: {e}")

    app.run(host="0.0.0.0", port=5000, debug=False)

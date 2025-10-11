# DEPLOYMENT GUIDE — Data Analytics Hub

## 📋 Prerequisites

Ensure you have the following installed:
- Linux (Ubuntu 20.04+)
- Docker CE (>= 20.x)
- Bash (POSIX compliant)
- Git
- Python 3.8+ (for local testing)

Environment variables required:
```bash
export MINIO_ACCESS_KEY=minioadmin
export MINIO_SECRET_KEY=minioadmin
export MINIO_ENDPOINT=minio:9000
export BUCKET_NAME=analytics-data
export MINIO_REGION=us-east-1

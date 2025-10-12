# Data Analytics Hub - S3 Data Service

A production-ready Flask application for managing analytics data with Minio S3 storage, featuring zero-downtime deployment and comprehensive DevSecOps practices.

## Table of Contents
- [Architecture](#architecture)
- [Features](#features)
- [Quick Start](#quick-start)
- [Environment Variables](#environment-variables)
- [Script Usage](#script-usage)
- [API Documentation](#api-documentation)
- [Implementation Assumptions](#implementation-assumptions)
- [Development](#development)

---

## Architecture

### System Architecture Diagram

```
┌─────────────────────────────────────────────────────────────────┐
│                         Client Layer                            │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐         │
│  │   Web App    │  │   CLI Tool   │  │   Scripts    │         │
│  └──────┬───────┘  └──────┬───────┘  └──────┬───────┘         │
└─────────┼──────────────────┼──────────────────┼────────────────┘
          │                  │                  │
          │          HTTP REST API              │
          └──────────────────┼──────────────────┘
                             │
┌────────────────────────────▼─────────────────────────────────────┐
│                     Application Layer                            │
│  ┌────────────────────────────────────────────────────────────┐ │
│  │              Flask Application (Gunicorn)                  │ │
│  │                                                            │ │
│  │  Endpoints:                                                │ │
│  │  • /health               - Basic health check             │ │
│  │  • /storage/health       - S3 connectivity check          │ │
│  │  • /data (POST)          - Upload JSON data               │ │
│  │  • /data (GET)           - List all files                 │ │
│  │  • /data/<filename> (GET)   - Retrieve specific file      │ │
│  │  • /data/<filename> (DELETE) - Delete file                │ │
│  │                                                            │ │
│  │  Features:                                                 │ │
│  │  • Connection Pooling (50 connections)                    │ │
│  │  • Automatic Retries (3 attempts, adaptive)               │ │
│  │  • Structured Logging (stdout/stderr)                     │ │
│  │  • Health Check Integration                               │ │
│  └────────────────────────────────────────────────────────────┘ │
│                             │                                    │
│                             │ boto3 S3 Client                    │
│                             │ (Connection Pool)                  │
└─────────────────────────────┼──────────────────────────────────┘
                              │
┌─────────────────────────────▼──────────────────────────────────┐
│                      Storage Layer                             │
│  ┌──────────────────────────────────────────────────────────┐ │
│  │                 Minio S3 Storage                         │ │
│  │                                                          │ │
│  │  Ports:                                                  │ │
│  │  • 9000 - S3 API                                        │ │
│  │  • 9001 - Web Console                                   │ │
│  │                                                          │ │
│  │  Bucket: analytics-data                                 │ │
│  │  ├── data_20250113_101530.json                         │ │
│  │  ├── data_20250113_102045.json                         │ │
│  │  └── ...                                                │ │
│  │                                                          │ │
│  │  Volume: minio-volume (persistent)                      │ │
│  └──────────────────────────────────────────────────────────┘ │
└────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────┐
│                    Infrastructure Layer                          │
│  ┌──────────────────────────────────────────────────────────┐  │
│  │              Docker Network: container-network            │  │
│  │                  (Bridge Driver)                          │  │
│  │                                                           │  │
│  │  Containers:                                              │  │
│  │  ┌──────────────┐              ┌──────────────┐         │  │
│  │  │  flask-app   │◄────────────►│    minio     │         │  │
│  │  │  :8000       │   Internal   │  :9000       │         │  │
│  │  └──────────────┘   Network    │  :9001       │         │  │
│  │                                 └──────────────┘         │  │
│  └──────────────────────────────────────────────────────────┘  │
│                                                                 │
│  ┌──────────────────────────────────────────────────────────┐  │
│  │         Docker Volume: minio-volume                       │  │
│  │         (Persistent Storage)                              │  │
│  └──────────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────────┘
```

### Blue-Green Deployment Flow

```
Initial State (Production - BLUE)
┌─────────────────────────────────────────┐
│  flask-app:8000  ◄── User Traffic       │
│  minio:9000                             │
└─────────────────────────────────────────┘

During Deployment (BLUE + GREEN)
┌─────────────────────────────────────────┐
│  flask-app:8000  ◄── User Traffic       │  BLUE (Production)
│  minio:9000                             │  Still serving
└─────────────────────────────────────────┘
                    │
┌─────────────────────────────────────────┐
│  flask-app-green:8001  ◄── Testing      │  GREEN (Staging)
│  minio-green:9010                       │  Health checks
└─────────────────────────────────────────┘
                    │
                    ▼
            Health Checks Pass?
                    │
        ┌───────────┴───────────┐
       Yes                     No
        │                       │
        ▼                       ▼
   Promote                  Rollback
   GREEN → BLUE             Remove GREEN
        │
        ▼
After Deployment (New BLUE)
┌─────────────────────────────────────────┐
│  flask-app:8000  ◄── User Traffic       │  New version
│  minio:9000      (3-5 sec downtime)     │  Production
└─────────────────────────────────────────┘
```

### Data Flow Diagram

```
┌─────────┐
│  Client │
└────┬────┘
     │ POST /data
     │ {"key": "value"}
     ▼
┌─────────────────┐
│  Flask App      │
│  • Validate     │
│  • Generate ID  │
│  • Add metadata │
└────┬────────────┘
     │ S3 PutObject
     │ data_20250113_123456.json
     ▼
┌─────────────────┐
│  Minio S3       │
│  • Store file   │
│  • Return ETag  │
└────┬────────────┘
     │ Success
     ▼
┌─────────────────┐
│  Response       │
│  201 Created    │
│  {filename: ... }
└─────────────────┘
```

---

## Features

### Application Features
- ✅ RESTful API for JSON data management
- ✅ S3-compatible storage with Minio
- ✅ Connection pooling (50 connections)
- ✅ Automatic retry logic (3 attempts)
- ✅ Comprehensive health checks
- ✅ Structured logging (Gunicorn-compatible)
- ✅ Non-root user execution (security)
- ✅ Production WSGI server (Gunicorn)

### DevSecOps / SRE Features
- ✅ Zero-downtime blue-green deployment
- ✅ Automated testing (syntax, imports, security)
- ✅ Health check automation
- ✅ Automatic rollback on failure
- ✅ Security hardening (non-root, minimal base)
- ✅ Container optimization (multi-stage builds)
- ✅ Secrets management via environment variables
- ✅ Comprehensive error handling

---

## Quick Start

```bash
# 1. Clone repository
git clone <repository-url>
cd data-analytics-hub

# 2. Configure environment
cd resources/
cp .env.example .env
nano .env  # Edit configuration

# 3. Deploy
cd ..
chmod +x bin/*.sh
./bin/deploy.sh

# 4. Verify
./bin/health-check.sh

# 5. Test API
curl http://localhost:8000/health
```

**Access Points:**
- API: http://localhost:8000
- Minio Console: http://localhost:9001 (minioadmin/minioadmin)

---

## Environment Variables

### Required Variables

| Variable | Description | Default | Example |
|----------|-------------|---------|---------|
| `MINIO_ENDPOINT` | Minio server address | `minio:9000` | `minio:9000` |
| `MINIO_ACCESS_KEY` | Minio access key | `minioadmin` | `your-access-key` |
| `MINIO_SECRET_KEY` | Minio secret key | `minioadmin` | `your-secret-key` |
| `BUCKET_NAME` | S3 bucket name | `analytics-data` | `analytics-data` |

### Performance Tuning

| Variable | Description | Default | Recommended |
|----------|-------------|---------|-------------|
| `MAX_POOL_CONNECTIONS` | S3 connection pool size | `50` | `50-100` |
| `S3_CONNECT_TIMEOUT` | Connection timeout (sec) | `5` | `5-10` |
| `S3_READ_TIMEOUT` | Read timeout (sec) | `30` | `30-60` |

### Application Settings

| Variable | Description | Default | Options |
|----------|-------------|---------|---------|
| `LOG_LEVEL` | Logging verbosity | `INFO` | `DEBUG`, `INFO`, `WARNING`, `ERROR` |
| `FLASK_ENV` | Flask environment | `production` | `production`, `development` |
| `FLASK_DEBUG` | Enable debug mode | `0` | `0` (off), `1` (on) |

### Gunicorn Configuration

| Variable | Description | Default | Formula |
|----------|-------------|---------|---------|
| `WEB_CONCURRENCY` | Number of workers | `4` | `(2 × CPU) + 1` |
| `THREADS_PER_WORKER` | Threads per worker | `2` | `2-4` for I/O bound |
| `WORKER_TIMEOUT` | Worker timeout (sec) | `60` | `30-300` |

### Example `.env` File

```bash
# Production Configuration
MINIO_ENDPOINT=minio:9000
MINIO_ACCESS_KEY=<generate-strong-key>
MINIO_SECRET_KEY=<generate-strong-secret>
BUCKET_NAME=analytics-data

# Performance
MAX_POOL_CONNECTIONS=50
S3_CONNECT_TIMEOUT=5
S3_READ_TIMEOUT=30

# Application
LOG_LEVEL=INFO
FLASK_ENV=production
FLASK_DEBUG=0

# Gunicorn
WEB_CONCURRENCY=4
THREADS_PER_WORKER=2
WORKER_TIMEOUT=60
```

**Generate Strong Credentials:**
```bash
# Generate random access key
openssl rand -base64 32

# Generate random secret key
openssl rand -base64 64
```

---

## Script Usage

### Directory Structure

```
project/
├── bin/
│   ├── build.sh         # Build images & setup infrastructure
│   ├── deploy.sh        # Zero-downtime deployment
│   ├── test.sh          # Test suite
│   └──health-check.sh  # Health verification
│   
├── resources/
│   ├── Dockerfile       # Application container
│   ├── flask_app.py     # Flask application
│   ├── requirements.txt # Python dependencies
│   └── .env            # Environment configuration
└── tests/
    └── test_app.py     # Unit tests 
```

### Script Descriptions

#### `bin/test.sh` - Test Suite

**Purpose:** Validate code quality and correctness before deployment

**Tests:**
- Python syntax validation
- Import checks
- Flask app initialization
- Dockerfile validation
- Environment file validation
- Code quality (flake8)
- Security scan (bandit)
- Unit tests (pytest)

**Usage:**
```bash
./bin/test.sh
echo $?  # Check exit code
```

**Exit Codes:**
- `0` - All tests passed
- `1` - Syntax error
- `2` - Import error
- `3` - Dockerfile error
- `4` - Environment error
- `5` - Unit test failure

---

#### `bin/health-check.sh` - Health Verification

**Purpose:** Verify running services are healthy

**Checks:**
- Application health endpoint
- Storage connectivity
- Minio availability
- Functional CRUD operations
- Container status

**Usage:**
```bash
# Check production
./bin/health-check.sh

# Check specific port
APP_PORT=8001 ./bin/health-check.sh

# Check custom container
APP_CONTAINER=flask-app-green ./bin/health-check.sh
```

**Environment Variables:**
- `APP_CONTAINER` - Container name (default: `flask-app`)
- `MINIO_CONTAINER` - Minio container (default: `minio`)
- `APP_PORT` - Application port (default: `8000`)
- `MINIO_PORT` - Minio port (default: `9000`)

---

#### `bin/deploy.sh` - Zero-Downtime Deployment

**Purpose:** Deploy application with zero downtime using blue-green strategy

**Flow:**
1. Run tests
2. Build new image
3. Deploy GREEN environment (alternate ports)
4. Verify GREEN health
5. Promote GREEN to BLUE (production)
6. Cleanup

**Usage:**
```bash
# Full deployment
./bin/deploy.sh

# First time deployment
./bin/deploy.sh  # Detects automatically

# Update deployment
./bin/deploy.sh  # Uses blue-green strategy
```

**Downtime:** 3-5 seconds during cutover

---

#### `bin/build.sh` - Build & Orchestration

**Purpose:** Build images and setup infrastructure (called by deploy.sh)

**Actions:**
- Check prerequisites
- Create Docker network
- Create Docker volume
- Pull Minio image
- Build Flask application image

**Usage:**
```bash
# Run manually
./bin/build.sh

# Usually called by deploy.sh
```

---

## API Documentation

### Endpoints

#### `GET /` - API Information
Returns service information and available endpoints.

**Response:**
```json
{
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
}
```

---

#### `GET /health` - Basic Health Check
Check if application is running.

**Response:**
```json
{
  "status": "healthy",
  "timestamp": "2025-01-13T10:30:00.000Z",
  "service": "data-analytics-service"
}
```

**Status Codes:**
- `200` - Healthy

---

#### `GET /storage/health` - Storage Health Check
Check if application can connect to Minio.

**Response (Healthy):**
```json
{
  "status": "healthy",
  "storage": "connected",
  "endpoint": "minio:9000"
}
```

**Response (Unhealthy):**
```json
{
  "status": "unhealthy",
  "storage": "disconnected",
  "error": "Connection refused"
}
```

**Status Codes:**
- `200` - Connected
- `503` - Disconnected

---

#### `POST /data` - Upload Data
Upload JSON data to S3 storage.

**Request:**
```bash
curl -X POST http://localhost:8000/data \
  -H "Content-Type: application/json" \
  -d '{"user": "john", "action": "login", "timestamp": "2025-01-13T10:30:00Z"}'
```

**Response:**
```json
{
  "message": "Data uploaded successfully",
  "filename": "data_20250113_103000.json",
  "bucket": "analytics-data"
}
```

**Status Codes:**
- `201` - Created
- `400` - No data provided
- `500` - Upload failed

---

#### `GET /data` - List All Files
List all data files in S3 storage.

**Request:**
```bash
curl http://localhost:8000/data
```

**Response:**
```json
{
  "bucket": "analytics-data",
  "count": 2,
  "files": [
    {
      "filename": "data_20250113_103000.json",
      "size": 156,
      "last_modified": "2025-01-13T10:30:00.000Z"
    },
    {
      "filename": "data_20250113_104500.json",
      "size": 203,
      "last_modified": "2025-01-13T10:45:00.000Z"
    }
  ]
}
```

**Status Codes:**
- `200` - Success
- `500` - List failed

---

#### `GET /data/<filename>` - Retrieve File
Retrieve a specific data file.

**Request:**
```bash
curl http://localhost:8000/data/data_20250113_103000.json
```

**Response:**
```json
{
  "filename": "data_20250113_103000.json",
  "data": {
    "user": "john",
    "action": "login",
    "timestamp": "2025-01-13T10:30:00Z"
  }
}
```

**Status Codes:**
- `200` - Success
- `404` - File not found
- `500` - Retrieve failed

---

#### `DELETE /data/<filename>` - Delete File
Delete a specific data file.

**Request:**
```bash
curl -X DELETE http://localhost:8000/data/data_20250113_103000.json
```

**Response:**
```json
{
  "message": "File deleted successfully",
  "filename": "data_20250113_103000.json"
}
```

**Status Codes:**
- `200` - Success
- `500` - Delete failed

---

## Implementation Assumptions

### Architecture Assumptions

1. **Single-Node Deployment**
   - Designed for single Docker host
   - Not using Docker Swarm or Kubernetes
   - Suitable for development/small production

2. **Shared Storage Volume**
   - Both BLUE and GREEN share same Minio volume
   - No data migration needed during deployment
   - Data persists across deployments

3. **Network Isolation**
   - All containers on same Docker bridge network
   - Internal communication via container names
   - External access via published ports

### Security Assumptions

1. **Non-Root Execution**
   - Dockerfile uses non-root user (appuser, UID 1001)
   - Reduces attack surface
   - Best practice for container security

2. **Secrets Management**
   - Credentials stored in `.env` file
   - Not committed to version control
   - Production should use secrets manager (AWS Secrets Manager, HashiCorp Vault)

3. **Network Security**
   - No TLS/SSL configured (assumes reverse proxy handles this)
   - Internal communication unencrypted
   - Production should add HTTPS termination

### Operational Assumptions

1. **Zero-Downtime Deployment**
   - 3-5 seconds downtime acceptable during cutover
   - Health checks sufficient for readiness
   - Automatic rollback on failure

2. **Resource Availability**
   - Sufficient CPU/memory for 2x containers during deployment
   - Ports 8001, 9010, 9011 available for GREEN deployment
   - Disk space for Docker images and logs

3. **Monitoring & Alerting**
   - External monitoring system recommended
   - Health check scripts can be used for monitoring
   - Logs sent to stdout/stderr for aggregation

### Data Assumptions

1. **JSON-Only Storage**
   - Application only handles JSON data
   - No binary file support
   - No large file handling (consider streaming for large files)

2. **Filename Generation**
   - Timestamp-based filenames
   - No duplicate handling within same second
   - Consider UUIDs for high-frequency uploads

3. **No Data Validation**
   - Application accepts any valid JSON
   - No schema validation
   - Consider adding JSON Schema validation

### Scalability Assumptions

1. **Vertical Scaling**
   - Scale by increasing worker/thread count
   - Adjust connection pool size
   - Monitor resource usage

2. **Horizontal Scaling** (Future)
   - Would require:
     - Load balancer
     - Distributed Minio (cluster mode)
     - Shared session storage
     - Container orchestration

3. **Performance Targets**
   - < 100ms response time for health checks
   - < 500ms for small file operations
   - 50 concurrent S3 connections sufficient

### Deployment Assumptions

1. **Blue-Green Strategy**
   - Chosen for simplicity and safety
   - Alternative strategies (canary, rolling) not implemented
   - Suitable for low-traffic applications

2. **Rollback Strategy**
   - Automatic rollback on health check failure
   - Manual rollback procedures documented
   - Previous version kept as docker image

3. **First Deployment**
   - Script detects first deployment automatically
   - No special initialization needed
   - Bucket created automatically

---

## Development

### Local Development Setup

```bash
# Install dependencies
pip3 install -r resources/requirements.txt
pip3 install pytest flake8 bandit  # Dev tools

# Run application locally
cd resources/
export $(cat .env | xargs)
python3 flask_app.py

# Run tests
cd ..
./bin/test.sh

# Code quality
flake8 resources/flask_app.py
bandit -r resources/flask_app.py
```

### Contributing

1. Create feature branch
2. Make changes
3. Run tests: `./bin/test.sh`
4. Test deployment: `./bin/deploy.sh`
5. Submit pull request

---

## Additional Resources

- [Deployment Guide](DEPLOYMENT.md) - Detailed deployment instructions
- [API Documentation](#api-documentation) - Complete API reference
- [Troubleshooting](DEPLOYMENT.md#troubleshooting) - Common issues and solutions
- [Day 2 Operations](DEPLOYMENT.md#day-2-operations) - Operational procedures

---

## Support

For issues or questions:
1. Check [DEPLOYMENT.md](DEPLOYMENT.md) troubleshooting section
2. Review logs: `docker logs flask-app`
3. Run health check: `./bin/health-check.sh`
4. Open an issue in the repository
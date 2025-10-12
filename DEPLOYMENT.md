# 🚀 Blue-Green Deployment Guide

## Prerequisites

Before deploying this stack, ensure the following are installed and configured:

* [ ] **Docker** (28.3.2 or later)
* [ ] **Python3** (pip flask pytest mock)
* [ ] **Environment variables** properly set in `resources/.env` file

---

## Deployment Steps

### Step 1: Ensure all scripts are executable

```bash
chmod +x bin/*.sh
```

### Step 2: Set Up Environment

```bash
cp .env.example .env
# Update with your environment-specific values
```

### Step 3: Run Green-Blue Deployment
```bash
# One command to deploy with zero downtime
./bin/deploy.sh
```
    What happens:

    1. Docker image builds
    2. Network and volume created
    3. Minio starts
    4. Flask application starts
    5. Health checks verify everything works

    Deployment takes: ~2-3 minutes

Deployment Flow:

┌─────────────────────────────────────────┐
│ 1. Build Image & Setup Infrastructure   │
└────────────┬────────────────────────────┘
             │
┌────────────▼────────────────────────────┐
│ 2. Deploy GREEN Environment             │
│    - Minio on ports 9010/9011           │
│    - Flask App on port 8001             │
└────────────┬────────────────────────────┘
             │
┌────────────▼────────────────────────────┐
│ 3. Verify GREEN Health                  │
│    - Minio health check                 │
│    - App health check                   │
│    - Storage connectivity               │
│    - Functional test (CRUD)             │
└────────────┬────────────────────────────┘
             │
      ┌──────▼──────┐
      │   Healthy?  │
      └──────┬──────┘
             │
        Yes  │  No
      ┌──────▼──────┐     ┌─────────────┐
      │  Promote    │     │  Rollback   │
      │  to BLUE    │     │  Remove     │
      │  Production │     │  GREEN      │
      └──────┬──────┘     └─────────────┘
             │
┌────────────▼────────────────────────────┐
│ 4. Final Verification                   │
│    - Production health checks           │
│    - Cleanup GREEN containers           │
└─────────────────────────────────────────┘

### Step 4: Run Tests
```bash
./bin/tests.sh
```

---

## Verification Steps

After deployment, confirm the stack is healthy:

1. **Check service health**

### Using script
```bash
./bin/health-check.sh
```

### Using curl

```bash
curl -f http://localhost:8000/health
curl -f http://localhost:8000/storage/health

curl -X POST http://localhost:8000/data \
  -H "Content-Type: application/json" \
  -d '{"test": "data", "timestamp": "'$(date -u +%Y-%m-%dT%H:%M:%SZ)'"}'

curl http://localhost:8000/data
```
2. **Inspect logs**

   ```bash
   docker logs flask-app --tail 20
   docker logs minio --tail 20
   ```
3. **Access Minio dashboard or UI**
   Navigate to: `http://localhost:9001/` and login with the MINIO_ROOT_USER and MINIO_ROOT_PASSWORD you configured.

4. **Run tests**

   ```bash
   ./bin/tests.sh
   ```

---

## Rollback Procedure
Automatic Rollback; the deployment script automatically rolls back if:

- GREEN health checks fail
- GREEN fails to start
- Functional tests fail

Since the deloy.sh is using a Blue-Green deployment strategy, there is no need for a manual rollback procedure.
If the GREEN (New) containers fail, they will not be removed and not be promoted to BLUE (Production).
This way, there is zero-downtime.


> ⚠️ You can always verify that the running (BLUE) services are healthy with `./bin/health-check.sh`.

---

## Troubleshooting

| Issue                                                | Possible Cause                        | Solution                                                         |
| ---------------------------------------------------- | ------------------------------------- | ---------------------------------------------------------------- |
| **403 Error on endpoints**                           | Mac OS uses ports 5000 and 7000 for its Control Centre | Try running your service on another port |
| **Deployment script fails with “permission denied”** | Script not executable                 | Run `chmod +x ./scripts/*.sh`                                    |
| **Test fail - "Import Error"**               | Missing Python dependencies | Run `pip3 install -r resources/requirements.txt` and run tests again                   |

---
## Day 2 Operations

### Scenario: Minio Becomes Unavailable

**Question:** What happens when Minio fails while the Flask application is running?

#### Impact Analysis

**Immediate Impact:**
- ✅ `/health` endpoint: **Still works** (basic health check doesn't depend on Minio)
- ❌ `/storage/health` endpoint: **Returns 503** (unhealthy)
- ❌ All `/data` endpoints: **Return 500** (internal server error)
- ✅ Application stays running (doesn't crash)
- ✅ Existing connections remain open

**Application Behavior:**
```python
# When Minio is unavailable, S3 operations fail:
try:
    s3_client.list_buckets()
except Exception as e:
    # Logs: "Storage health check failed: Connection refused"
    return jsonify({'status': 'unhealthy'}), 503
```

**User Experience:**
- API returns errors for data operations
- Health check endpoint shows degraded state
- No data loss (data persists in Minio volume)

#### Detection Methods

**1. Automated Monitoring (Recommended)**

```bash
# Set up health check monitoring (cron)
*/1 * * * * /path/to/bin/health-check.sh || /path/to/alert.sh

# alert.sh example:
#!/bin/bash
echo "ALERT: Service health check failed at $(date)" | \
  mail -s "Data Analytics Hub - Health Check Failed" ops@company.com
```

**2. Application Logs**

```bash
# Watch for storage errors
docker logs flask-app -f | grep -i "storage.*failed\|minio.*error"

# Example error logs:
# [ERROR] Storage health check failed: HTTPConnectionPool(host='minio', port=9000): Max retries exceeded
# [ERROR] Upload failed: Could not connect to the endpoint URL
```

**3. Metrics & Alerting**

```bash
# Export metrics (if Prometheus configured)
curl http://localhost:8000/metrics

# Alert on:
# - storage_health_check_failures > 3
# - http_5xx_responses_total increasing
# - request_duration_seconds > threshold
```

**4. Container Health Status**

```bash
# Docker reports container health
docker ps --format "{{.Names}}: {{.Status}}"
# minio: Up 2 hours (unhealthy)  ← Indicator

# Check health logs
docker inspect minio --format='{{json .State.Health}}' | jq
```

#### Recovery Procedures

**Automatic Recovery (Application Level):**

The application is designed to recover automatically:
```python
# S3 client uses retry logic
Config(
    retries={
        'max_attempts': 3,
        'mode': 'adaptive'
    }
)
```

**When Minio comes back:**
1. S3 client automatically retries failed requests
2. Health checks start passing
3. Normal operations resume
4. No application restart needed

**Manual Recovery Steps:**

**Step 1: Diagnose Minio Issue**
```bash
# Check if Minio container is running
docker ps -a | grep minio

# Check Minio logs
docker logs minio --tail 100

# Common issues:
# - Out of memory
# - Disk full
# - Corrupted data
# - Network issues
```

**Step 2: Quick Recovery (Restart)**
```bash
# If Minio stopped
docker start minio

# If Minio running but unhealthy
docker restart minio

# Wait for Minio to be ready
for i in {1..30}; do
  if curl -sf http://localhost:9000/minio/health/live; then
    echo "Minio is ready"
    break
  fi
  echo "Waiting for Minio... ($i/30)"
  sleep 2
done

# Verify recovery
./bin/health-check.sh
```

**Step 3: Full Recovery (Redeploy)**
```bash
# If restart doesn't work, redeploy
./bin/teardown-app.sh
./bin/deploy.sh

# Data persists (stored in volume)
```

**Step 4: Data Verification**
```bash
# After recovery, verify data integrity
curl http://localhost:8000/data
# Should list all files

# Test CRUD operations
curl -X POST http://localhost:8000/data \
  -H "Content-Type: application/json" \
  -d '{"test":"recovery-test"}'

# Verify in Minio Console
open http://localhost:9001
```

#### Preventive Measures

**1. Resource Limits**
```bash
# Set memory limits to prevent OOM
docker update --memory="2g" --memory-swap="2g" minio

# Set restart policy
docker update --restart=unless-stopped minio
```

**2. Health Check Configuration**
```bash
# Ensure Docker health checks are configured
docker inspect minio --format='{{json .State.Health}}' | jq

# Health check should test actual functionality
# Not just process existence
```

**3. Monitoring & Alerting**
```bash
# Set up Prometheus + Grafana
# Or use cloud monitoring (CloudWatch, Datadog, etc.)

# Alert on:
# - Minio unavailable > 1 minute
# - Storage health check failures
# - Disk space < 10%
# - Memory usage > 80%
```

**4. Data Backup**
```bash
# Regular backups of Minio volume
docker run --rm \
  -v minio-volume:/data \
  -v $(pwd)/backups:/backup \
  alpine tar czf /backup/minio-backup-$(date +%Y%m%d).tar.gz /data

# Schedule daily backups
0 2 * * * /path/to/backup-script.sh
```

**5. High Availability (Production)**

For production environments:
```bash
# Run multiple Minio instances
# Use Minio distributed mode
# Configure Flask app with failover endpoints

# Example .env:
MINIO_ENDPOINT=minio-1:9000,minio-2:9000,minio-3:9000
```

#### Recovery Time Objective (RTO)

| Scenario | Detection Time | Recovery Time | Total RTO |
|----------|---------------|---------------|-----------|
| Minio container stopped | < 1 min | < 30 sec | < 2 min |
| Minio process crashed | < 1 min | < 30 sec | < 2 min |
| Minio data corruption | < 5 min | 5-30 min* | 5-35 min |
| Volume full | < 5 min | 2-10 min | 7-15 min |

*Depends on backup size and restore method

#### Testing Failure Scenarios

**Simulate Minio failure:**
```bash
# Stop Minio
docker stop minio

# Test application behavior
curl http://localhost:8000/health
# Should still work

curl http://localhost:8000/storage/health
# Should return 503

curl http://localhost:8000/data
# Should return 500

# Check logs
docker logs flask-app --tail 20
# Should show connection errors

# Recover
docker start minio
sleep 5

# Verify recovery
./bin/health-check.sh
```

**Runbook for On-Call Engineer:**

1. **Receive Alert**: "Storage health check failed"
2. **Immediate Actions**:
   ```bash
   # Check status
   docker ps -a | grep minio
   docker logs minio --tail 50
   
   # Try restart
   docker restart minio
   sleep 10
   
   # Verify
   ./bin/health-check.sh
   ```

3. **If Restart Fails**:
   ```bash
   # Check resources
   docker stats minio --no-stream
   df -h
   
   # Check volume
   docker volume inspect minio-volume
   
   # Redeploy if needed
   ./bin/teardown-app.sh
   ./bin/deploy.sh
   ```

4. **Post-Incident**:
   ```bash
   # Verify data
   curl http://localhost:8000/data
   
   # Check logs for root cause
   docker logs minio --since 1h
   
   # Document incident
   # Update monitoring if needed
   ```

---

## Summary

**Key Points:**
- ✅ Zero-downtime deployment with automatic rollback
- ✅ Comprehensive health checks at every stage
- ✅ Graceful handling of Minio failures
- ✅ Automatic retry and recovery
- ✅ Clear detection and recovery procedures

**For Help:**
- Check logs: `docker logs flask-app`
- Run health check: `./bin/health-check.sh`
- Review this guide
- Check [README.md](README.md) for architecture details

---
## Notes

* Keep environment configs versioned and separate per environment (`.env.dev`, `.env.prod`, etc.)
* Update this file whenever deployment scripts or infrastructure change.

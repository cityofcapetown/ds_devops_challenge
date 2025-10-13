# DEPLOYMENT GUIDE

## 1. Prerequisites

### System Requirements
- Ubuntu 20.04 or later (Linux environment)
- Docker Community Edition installed and running
- Git installed
- Python 3.9+ installed
- Internet connection to pull images

### User Permissions
Ensure your user has permission to run Docker without `sudo`:

```buildoutcfg
sudo usermod -aG docker $USER
newgrp docker
```

Step-by-Step Deployment Instructions

Clone the Repository
git clone <your-fork-url>
cd https://github.com/liyabonasaki/ds_devops_challenge.git

Make Scripts Executable
```buildoutcfg
chmod +x bin/*.sh
```

Deploy the Stack

This script will:

- Check system prerequisites
- Build the Docker image
- Deploy the Flask and MinIO containers
- Perform initial health checks
```buildoutcfg
./bin/deploy.sh
```

How to Run the Deployment Scripts
```buildoutcfg
./bin/deploy.sh
```

Run Application Tests
```buildoutcfg
./bin/test.sh
```

Perform Health Check
```buildoutcfg
./bin/health-check.sh
```

Troubleshooting

Issue 1: “Cannot connect to MinIO endpoint”
Cause: MinIO container is not yet ready.
Fix:

```buildoutcfg
docker ps
docker logs minio
```

If not running, start it manually:
```buildoutcfg
docker start minio
```

Issue 2: “Port already in use”
Cause: Another service is using the same port.
Fix:
Edit .env to change ports, e.g.:
```buildoutcfg
APP_PORT=5050
MINIO_PORT=9050
```

Then redeploy:
```buildoutcfg
./bin/deploy.sh
```

Issue 3: “Permission denied writing to /data”
Cause: Docker volume misconfigured or corrupted.
Fix:

```buildoutcfg
docker volume rm minio_data
docker volume create minio_data
./bin/deploy.sh
```

How to Verify the Deployment Was Successful

Check Running Containers
```buildoutcfg
docker ps
```
You should see:
```buildoutcfg
CONTAINER ID   IMAGE        NAME       STATUS         PORTS
xxxxxx         data-app     data-app   Up             0.0.0.0:5000
xxxxxx         minio/minio  minio      Up             0.0.0.0:9000, 0.0.0.0:9001

```
Check Application Health
```buildoutcfg
curl http://localhost:5000/health
```

How to Perform a Rollback

If a new deployment fails, rollback to the previous stable image:
Step 1: Stop the Faulty Container
```buildoutcfg
docker stop data-app || true
docker rm data-app   || true
```
Step 2: Run Previous Stable Version

```buildoutcfg
docker run -d \
  --name data-app \
  --network app-network \
  -p 5000:5000 \
  -e MINIO_ENDPOINT=minio:9000 \
  data-app:previous-stable
```

Verify Health
```buildoutcfg
./bin/health-check.sh
```
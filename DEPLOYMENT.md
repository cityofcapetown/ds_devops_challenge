# 🚀 Blue-Green Deployment Guide

## Prerequisites

Before deploying this stack, ensure the following are installed and configured:

* [ ] **Docker** (28.3.2 or later)
* [ ] **Python3**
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

### Step 4: Run Tests
```bash
./bin/tests.sh
```

## Troubleshooting

| Issue                                                | Possible Cause                        | Solution                                                         |
| ---------------------------------------------------- | ------------------------------------- | ---------------------------------------------------------------- |
| **403 Error on endpoints**                           | Mac OS uses ports 5000 and 7000 for its Control Centre | Try running your service on another port |
| **Deployment script fails with “permission denied”** | Script not executable                 | Run `chmod +x ./scripts/*.sh`                                    |
| **App not reachable after deployment**               | Service not exposed or firewall rules | Run `kubectl get svc` and verify `EXTERNAL-IP`                   |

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
```
2. **Inspect logs**

   ```bash
   docker logs <container-name>
   ```
3. **Access Minio dashboard or UI**
   Navigate to: `http://localhost:9001/` and login with the MINIO_ROOT_USER and MINIO_ROOT_PASSWORD you configured.

4. **Run tests**

   ```bash
   ./bin/tests.sh
   ```

---

## Rollback Procedure

Since the deloy.sh is using a Blue-Green deployment strategy, there is no need for a manual rollback procedure.
If the GREEN (New) containers fail to deploy or fail the healthchecks, they will not be removed and not be promoted to BLUE (Production).
This way, there is zero-downtime.

> ⚠️ You can always verify that the running (BLUE) services are healthy with `./bin/health-check.sh`.

---

## Notes

* Keep environment configs versioned and separate per environment (`.env.dev`, `.env.prod`, etc.)
* Update this file whenever deployment scripts or infrastructure change.

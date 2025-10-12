# Deployment Guide

## OS used - WSL to build and test
Ubuntu 22.04  
Ubuntu 24.04

## Prerequisites
Docker installed
```bash
apt install docker.io python3 python3-venv pip git 
``` 
Access to required ports (8000, 9000, 9001)

## Deployment Steps
Build and run MinIO:  
Deploy app
```bash
./bin/deploy.sh
``` 
Test deploy
```bash  
./bin/test.sh
``` 
Run Health checks
```bash  
./bin/health_check.sh  
```  

## Troubleshooting

Container fails to start: Check logs 
```bash  
docker logs <container_name>  
```  
Health check fails: Ensure the ports are exposed and MinIO credentials are correct.
```bash  
./bin/health-check.sh  
```  
Linting fails: Run flake8 app.py manually to view errors.
```bash   
flake8 app.py  
```  

## Rollback

Stop the new myapp container
```bash  
docker ps -a  
doocker stop <container_id>  
```  
Re-create with previous image app
```bash  
docker run -d --name myapp <previous_image>  
```  


## Day 2 Operations

### Scenario: MinIO becomes unavailable

Impact: 
- myapp cannot retrieve data and health checks failed.

Detection:
- Monitor health endpoint /storage/health and container logs.

Recovery:
- Reconnect myapp to MinIO
```bash  
docker network inspect analytics-net  
docker network connect analytics-net myapp  
```  
- Restart MinIO container
```bash  
docker restart myapp  
```  
- Run health-check.sh to verify recovery  
```bash  
./bin/health-check.sh  
```  

Additionally you can curl or ping minio from the container to test  
```bash  
docker exec -it myapp /bin/sh  
ping minio  
curl http://minio:9000/minio/health/live  
```  

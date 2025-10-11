#!/usr/bin/env bash
set -euo pipefail

# ================== CONFIG ==================
APP_IMAGE="data-app"
APP_TAG="latest"
BACKUP_TAG="rollback"
PYTHON_FILES="./resources"
DEPLOY_SCRIPT="./bin/deploy-app.sh"
TEST_SCRIPT="./bin/test.sh"
HEALTH_SCRIPT="./bin/health-check.sh"

# ================== FUNCTIONS ==================
log() { echo -e "\033[1;34m[INFO]\033[0m $*"; }
warn() { echo -e "\033[1;33m[WARN]\033[0m $*"; }
error() { echo -e "\033[1;31m[ERROR]\033[0m $*" >&2; exit 1; }

check_dependency() {
  command -v "$1" >/dev/null 2>&1 || error "Missing dependency: $1"
}

rollback() {
  warn "Rolling back to previous image..."
  docker tag "${APP_IMAGE}:${BACKUP_TAG}" "${APP_IMAGE}:${APP_TAG}" || warn "No previous image found to rollback"
  docker rm -f data-app || true
  docker run -d --name data-app "${APP_IMAGE}:${APP_TAG}" || warn "Rollback failed!"
}

# ================== CHECK DEPENDENCIES ==================
log "Checking required tools..."
check_dependency docker
check_dependency python3
check_dependency flake8

# ================== LINT PYTHON CODE ==================
log "Running Python linting..."
flake8 "$PYTHON_FILES" || error "Linting failed. Fix issues before deploying."

# ================== RUN TESTS ==================
log "Running tests..."
bash "$TEST_SCRIPT" || error "Tests failed. Aborting deployment."

# ================== BACKUP EXISTING IMAGE ==================
if docker image inspect "${APP_IMAGE}:${APP_TAG}" >/dev/null 2>&1; then
  log "Backing up current image..."
  docker tag "${APP_IMAGE}:${APP_TAG}" "${APP_IMAGE}:${BACKUP_TAG}"
fi

# ================== BUILD NEW IMAGE ==================
log "Building new Docker image..."
docker build -t "${APP_IMAGE}:${APP_TAG}" . || { rollback; error "Build failed."; }

# ================== DEPLOY STACK ==================
log "Deploying stack..."
if ! bash "$DEPLOY_SCRIPT"; then
  rollback
  error "Deployment failed. Rolled back to previous version."
fi

# ================== HEALTH CHECK ==================
log "Running post-deployment health checks..."
if ! bash "$HEALTH_SCRIPT"; then
  rollback
  error "Health check failed. Rolled back to previous version."
fi

# ================== SUCCESS ==================
log "✅ Deployment completed successfully!"
exit 0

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
VENV_DIR=".venv"
CONTAINER_NAME="data-app"
FLASK_PORT=5000

# ================== FUNCTIONS ==================
log() { echo -e "\033[1;34m[INFO]\033[0m $*"; }
warn() { echo -e "\033[1;33m[WARN]\033[0m $*"; }
error() { echo -e "\033[1;31m[ERROR]\033[0m $*" >&2; exit 1; }

check_dependency() {
  command -v "$1" >/dev/null 2>&1 || error "Missing dependency: $1"
}

rollback() {
  warn "Rolling back to previous image..."
  if docker image inspect "${APP_IMAGE}:${BACKUP_TAG}" >/dev/null 2>&1; then
    docker tag "${APP_IMAGE}:${BACKUP_TAG}" "${APP_IMAGE}:${APP_TAG}"
    docker rm -f "${CONTAINER_NAME}" || true
    log "Restarting previous container..."
    docker run -d --name "${CONTAINER_NAME}" -p ${FLASK_PORT}:${FLASK_PORT} "${APP_IMAGE}:${APP_TAG}" || warn "Rollback container failed!"
  else
    warn "No backup image found, cannot rollback."
  fi
}

# ================== CHECK DEPENDENCIES ==================
check_dependency docker
check_dependency curl
check_dependency python3
check_dependency pip3

# ================== OS DETECTION ==================
OS_TYPE=$(uname -s)
log "Detected OS: $OS_TYPE"

USE_VENV=false
if [[ "$OS_TYPE" == "Linux" ]]; then
    if python3 -m venv --help >/dev/null 2>&1; then
        USE_VENV=true
    else
        log "Installing python3-venv..."
        sudo apt update && sudo apt install -y python3-venv python3-pip
        USE_VENV=true
    fi
    rm -rf "$VENV_DIR"
    python3 -m venv "$VENV_DIR"
    source "$VENV_DIR/bin/activate"
elif [[ "$OS_TYPE" == MINGW* || "$OS_TYPE" == MSYS* || "$OS_TYPE" == CYGWIN* ]]; then
    log "Windows detected, will use --user Python installs"
fi

# ================== INSTALL PYTHON DEPENDENCIES ==================
install_python_deps() {
    if $USE_VENV; then
        log "Installing Python dependencies in virtual environment..."
        pip install --upgrade pip setuptools wheel
        pip install -r "$PYTHON_FILES/requirements.txt"
        pip install flake8 pytest pytest-flask pytest-mock
        export PATH="$VENV_DIR/bin:$PATH"
    else
        log "Installing Python dependencies for user..."
        python3 -m pip install --user --upgrade pip setuptools wheel
        python3 -m pip install --user -r "$PYTHON_FILES/requirements.txt"
        python3 -m pip install --user flake8 pytest pytest-flask pytest-mock
        export PATH="$HOME/.local/bin:$PATH"
    fi
}

# ================== OPTIONAL: LINTING ==================
# install_python_deps
# log "Running linting..."
# flake8 "$PYTHON_FILES" || error "Linting failed"

# ================== OPTIONAL: RUN TESTS ==================
# install_python_deps
# log "Running tests..."
# bash "$TEST_SCRIPT" || error "Tests failed. Aborting deployment."

# ================== BACKUP EXISTING IMAGE ==================
if docker image inspect "${APP_IMAGE}:${APP_TAG}" >/dev/null 2>&1; then
  log "Backing up current image..."
  docker tag "${APP_IMAGE}:${APP_TAG}" "${APP_IMAGE}:${BACKUP_TAG}"
fi

# ================== BUILD NEW IMAGE ==================
log "Building new Docker image..."
docker build -t "${APP_IMAGE}:${APP_TAG}" . || { rollback; error "Build failed"; }

# ================== DEPLOY STACK ==================
log "Deploying stack using ${DEPLOY_SCRIPT}..."
if ! bash "$DEPLOY_SCRIPT"; then
  rollback
  error "Deployment failed. Rolled back to previous version."
fi

# ================== POST-DEPLOYMENT HEALTH CHECK ==================
install_python_deps
log "Running post-deployment health checks..."
if ! bash "$HEALTH_SCRIPT"; then
  rollback
  error "Health check failed. Rolled back to previous version."
fi

# ================== SUCCESS ==================
log "Deployment completed successfully!"
[[ -n "${VIRTUAL_ENV-}" ]] && deactivate
exit 0

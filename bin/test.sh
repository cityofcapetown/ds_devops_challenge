#!/usr/bin/env bash
set -euo pipefail

log() { echo -e "\033[1;34m[TEST]\033[0m $*"; }
error() { echo -e "\033[1;31m[ERROR]\033[0m $*" >&2; exit 1; }

# ===== CHECK DEPENDENCIES =====
check_dependency() {
  command -v "$1" >/dev/null 2>&1 || error "Missing dependency: $1"
}

check_dependency python3
check_dependency pip3

# ===== INSTALL TEST DEPENDENCIES =====
if [ ! -f "./resources/requirements.txt" ]; then
  error "requirements.txt not found in ./resources"
fi

log "Installing dependencies from requirements.txt..."
pip3 install --upgrade pip || error "Failed to upgrade pip"
pip3 install --no-cache-dir -r ./resources/requirements.txt || error "Failed to install dependencies"

# Ensure pytest is installed
log "Installing pytest..."
pip3 install --upgrade pytest || error "Failed to install pytest"

# ===== RUN TESTS =====
log "Running unit tests..."
if ! python3 -m pytest -q --disable-warnings --maxfail=1 ./resources; then
    error "Unit tests failed."
fi

log " All tests passed successfully."

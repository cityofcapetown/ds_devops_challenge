#!/usr/bin/env bash
set -euo pipefail

log() { echo -e "\033[1;34m[TEST]\033[0m $*"; }
error() { echo -e "\033[1;31m[ERROR]\033[0m $*" >&2; exit 1; }

check_dependency() {
  command -v "$1" >/dev/null 2>&1 || error "Missing dependency: $1"
}

check_dependency python3
check_dependency pytest

log "Running unit tests..."
pytest -q --disable-warnings --maxfail=1 ./resources || error "Unit tests failed."
log "✅ All tests passed successfully."

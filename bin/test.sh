#!/bin/bash
set -euo pipefail

# ===========================================================
# test.sh - Run all unit tests for the Flask app
# ===========================================================

#-------------------------------------------------------------------------------
# Colors
#-------------------------------------------------------------------------------
readonly GREEN='\033[0;32m'
readonly RED='\033[0;31m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly NC='\033[0m'

#-------------------------------------------------------------------------------
# Helper Functions
#-------------------------------------------------------------------------------
log() { echo -e "${BLUE}[TEST]${NC} $*"; }
success() { echo -e "${GREEN}✓${NC} $*"; }
error() { echo -e "${RED}✗${NC} $*" >&2; }
warn() { echo -e "${YELLOW}⚠${NC} $*"; }

#-------------------------------------------------------------------------------
# Script Start
#-------------------------------------------------------------------------------
echo "══════════════════════════════════════════════════════════"
log " Running Flask App Unit Tests"
echo "══════════════════════════════════════════════════════════"

# Activate virtual environment if available
if [ -d ".venv" ]; then
  log "Activating virtual environment..."
  source .venv/bin/activate
else
  warn "No virtual environment found — using system Python."
fi

# Ensure pytest is installed
if ! command -v pytest &> /dev/null; then
  warn "pytest not found. Installing..."
  pip install pytest pytest-flask > /dev/null
  success "pytest installed successfully."
fi

#-------------------------------------------------------------------------------
# Run Tests
#-------------------------------------------------------------------------------
log "Running pytest on resources/tests/test_app.py..."

if pytest resources/tests/test_app.py -v --disable-warnings --maxfail=3 --tb=short; then
  echo "══════════════════════════════════════════════════════════"
  success "All tests passed successfully!"
  echo "══════════════════════════════════════════════════════════"
else
  echo "══════════════════════════════════════════════════════════"
  error "Some tests failed! Check output above for details."
  echo "══════════════════════════════════════════════════════════"
  exit 1
fi

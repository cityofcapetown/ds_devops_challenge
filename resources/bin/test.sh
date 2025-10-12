#!/bin/bash
set -euo pipefail

# Logging
log() { echo "[`date '+%Y-%m-%d %H:%M:%S'`] $*"; }

# Resolve script directory so venv path is relative to script
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VENV_DIR="$SCRIPT_DIR/.venv"

# Create virtual environment if it doesn't exist
if [ ! -d "$VENV_DIR" ]; then
    log "Creating Python virtual environment..."
    python3 -m venv "$VENV_DIR"
fi

# Activate virtual environment
source "$VENV_DIR/bin/activate"

# Upgrade pip inside venv
pip install --upgrade pip --quiet

# Install required testing tools
pip install --quiet flake8 pytest

# Run lint
log "Running Python lint checks..."
flake8 app.py || log "Linting issues found: please review, continuing..."

# Install application dependencies
if [ -f "$SCRIPT_DIR/../requirements.txt" ]; then
    log "Installing application dependencies..."
    pip install --quiet -r "$SCRIPT_DIR/../requirements.txt"
fi

# Run unit tests
log "Running unit tests..."
# pytest -q || { log "Tests failed"; exit 1; }
PYTHONPATH=. pytest -q tests || { log "Tests failed"; exit 1; }

log "All tests passed successfully."

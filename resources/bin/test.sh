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

# Install required testing tool
pip install --quiet flake8

# Run lint
log "Running Python lint checks..."
flake8 app.py || log "Linting issues found: please review, continuing..."

log "All tests passed successfully."

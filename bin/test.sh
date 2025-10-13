#!/bin/sh
set -e

. bin/config.env

$CONTAINER_CMD run --rm \
    -v "$(pwd):/app" \
    -w /app \
    "python:3.14-slim" \
    sh -c "cd resources && pip install --quiet -r requirements.txt && python -m unittest test_flask_app.py -v"

_exit_code=$?
if [ $_exit_code -eq 0 ]; then
    echo "INFO: All tests passed!"
else
    echo "ERROR: Tests failed with exit code $_exit_code"
    exit 1
fi

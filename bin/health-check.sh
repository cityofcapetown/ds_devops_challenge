#!/bin/sh
set -e

. bin/config.env

is_service_running () {
    if [ "$($CONTAINER_CMD ps -q -f name=^"$1"$)" ]; then
        return 0        
    fi
    return 1
}

is_service_healthy () {

    if [ "$($CONTAINER_CMD inspect -f '{{.State.Health.Status}}' "$1")" = "healthy" ]; then
        return 0
    fi
    return 1
}

check_service () {
    if is_service_running "$1"; then
        echo "INFO: $1 is running..."
    else
        echo "ERROR: $1 is not running...."
        exit 1
    fi

    if is_service_healthy "$1"; then
        echo "INFO: $1 is healthy..."
    else
        echo "ERROR: $1 is not healthy...."
        exit 1
    fi
}

check_storage_connected () {
    response=$(curl -sf "http://localhost:$APP_PORT/storage/health" || true)
    if [ -z "$response" ]; then
        echo "ERROR: No response from storage/health"
        exit 1
    fi
    status=$(echo "$response" | grep -o '"status":"[^"]*' | cut -d'"' -f4)
    storage=$(echo "$response" | grep -o '"storage":"[^"]*' | cut -d'"' -f4)
    if [ "$status" = "healthy" ] && [ "$storage" = "connected" ]; then
        echo "INFO: Storage: '$storage', status: '$status'"
        return 0
    fi
    echo "ERROR: Storage: '$storage', status: '$status'"
    exit 1
}

main () {
    check_service minio
    check_service "$APP_NAME"
    check_storage_connected
}

if [ $# -eq 1 ]; then
    main "$@"
fi

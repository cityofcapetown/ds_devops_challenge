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

main () {
    check_service minio
    check_service "$APP_NAME"
}

if [ $# -eq 1 ]; then
    main "$@"
fi

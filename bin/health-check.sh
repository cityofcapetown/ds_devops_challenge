#!/bin/bash

#===============================================================================
# Health Check Script - Can run standalone or as part of deployment
#===============================================================================

set -euo pipefail

#-------------------------------------------------------------------------------
# Configuration
#-------------------------------------------------------------------------------
readonly APP_CONTAINER="${APP_CONTAINER:-flask-app}"
readonly MINIO_CONTAINER="${MINIO_CONTAINER:-minio}"
readonly APP_PORT="${APP_PORT:-8000}"
readonly MINIO_PORT="${MINIO_PORT:-9000}"
readonly TIMEOUT=10
readonly MAX_RETRIES=5

readonly GREEN='\033[0;32m'
readonly RED='\033[0;31m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly NC='\033[0m'

#-------------------------------------------------------------------------------
# Helper Functions
#-------------------------------------------------------------------------------
log() { echo -e "${BLUE}[HEALTH]${NC} $*"; }
success() { echo -e "${GREEN}✓${NC} $*"; }
error() { echo -e "${RED}✗${NC} $*" >&2; }
warn() { echo -e "${YELLOW}⚠${NC} $*"; }

#-------------------------------------------------------------------------------
# Check endpoint with retries
#-------------------------------------------------------------------------------
check_endpoint() {
    local url=$1
    local name=$2
    local retries=${MAX_RETRIES}
    
    for i in $(seq 1 $retries); do
        if curl -sf --max-time "$TIMEOUT" "$url" >/dev/null 2>&1; then
            return 0
        fi
        [ $i -lt $retries ] && sleep 2
    done
    return 1
}

#-------------------------------------------------------------------------------
# Functional test
#-------------------------------------------------------------------------------
functional_test() {
    local test_data='{"test":"health-check","timestamp":"'$(date -u +%Y-%m-%dT%H:%M:%SZ)'"}'
    
    # Upload
    local response=$(curl -sf --max-time "$TIMEOUT" \
        -X POST \
        -H "Content-Type: application/json" \
        -d "$test_data" \
        "http://localhost:${APP_PORT}/data" 2>&1)
    
    if ! echo "$response" | grep -q "filename"; then
        return 1
    fi
    
    local filename=$(echo "$response" | grep -o '"filename":"[^"]*"' | cut -d'"' -f4)
    
    # Retrieve
    if ! curl -sf --max-time "$TIMEOUT" \
        "http://localhost:${APP_PORT}/data/${filename}" >/dev/null 2>&1; then
        return 1
    fi
    
    # Delete
    curl -sf --max-time "$TIMEOUT" \
        -X DELETE \
        "http://localhost:${APP_PORT}/data/${filename}" >/dev/null 2>&1 || true
    
    return 0
}

#-------------------------------------------------------------------------------
# Main Health Check
#-------------------------------------------------------------------------------
main() {
    echo ""
    echo "═══════════════════════════════════════════════════════════════"
    echo "  Health Check"
    echo "═══════════════════════════════════════════════════════════════"
    echo ""
    
    local failed=0
    
    # Check app health
    log "Checking application health..."
    if check_endpoint "http://localhost:${APP_PORT}/health" "App Health"; then
        success "Application health: OK"
    else
        error "Application health: FAILED"
        failed=1
    fi
    
    # Check storage health
    log "Checking storage connectivity..."
    if check_endpoint "http://localhost:${APP_PORT}/storage/health" "Storage Health"; then
        success "Storage connectivity: OK"
    else
        error "Storage connectivity: FAILED"
        failed=1
    fi
    
    # Check Minio health
    log "Checking Minio health..."
    if check_endpoint "http://localhost:${MINIO_PORT}/minio/health/live" "Minio Health"; then
        success "Minio health: OK"
    else
        error "Minio health: FAILED"
        failed=1
    fi
    
    # Functional test
    log "Running functional test (CRUD operations)..."
    if functional_test; then
        success "Functional test: OK"
    else
        warn "Functional test: FAILED (non-critical)"
    fi
    
    # Container status
    log "Checking container status..."
    if docker ps --filter "name=${APP_CONTAINER}" --filter "name=${MINIO_CONTAINER}" \
        --format "{{.Names}}: {{.Status}}" | grep -q "Up"; then
        success "Containers: Running"
        docker ps --filter "name=${APP_CONTAINER}" --filter "name=${MINIO_CONTAINER}" \
            --format "  • {{.Names}}: {{.Status}}"
    else
        warn "Some containers may not be running"
    fi
    
    echo ""
    
    if [ $failed -eq 0 ]; then
        echo "═══════════════════════════════════════════════════════════════"
        success "All Health Checks Passed"
        echo "═══════════════════════════════════════════════════════════════"
        echo ""
        exit 0
    else
        echo "═══════════════════════════════════════════════════════════════"
        error "Health Checks Failed"
        echo "═══════════════════════════════════════════════════════════════"
        echo ""
        echo "Troubleshooting:"
        echo "  • Check logs: docker logs flask-app"
        echo "  • Check status: docker ps"
        echo "  • Verify network: docker network inspect container-network"
        echo ""
        exit 1
    fi
}

main "$@"
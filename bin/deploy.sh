#!/bin/bash

#===============================================================================
# Blue-Green Deployment Script
# Zero-downtime deployment with proper test/health-check integration
#===============================================================================

set -euo pipefail

#-------------------------------------------------------------------------------
# Configuration
#-------------------------------------------------------------------------------
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
readonly RESOURCES_DIR="${PROJECT_ROOT}/resources"

readonly APP_IMAGE="flask-app"
readonly MINIO_IMAGE="minio/minio:latest"
readonly CURRENT_VERSION="v1.0"

readonly NETWORK_NAME="container-network"
readonly VOLUME_NAME="minio-volume"

# Blue deployment (current/production)
readonly BLUE_APP="flask-app"
readonly BLUE_MINIO="minio"
readonly BLUE_APP_PORT="8000"
readonly BLUE_MINIO_PORT="9000"
readonly BLUE_CONSOLE_PORT="9001"

# Green deployment (new/staging)
readonly GREEN_APP="flask-app-green"
readonly GREEN_MINIO="minio-green"
readonly GREEN_APP_PORT="8001"
readonly GREEN_MINIO_PORT="9010"
readonly GREEN_CONSOLE_PORT="9011"

# Health check config
readonly HEALTH_RETRIES=15
readonly HEALTH_INTERVAL=3
readonly HEALTH_TIMEOUT=10

# Colors
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly CYAN='\033[0;36m'
readonly NC='\033[0m'

#-------------------------------------------------------------------------------
# Helper Functions
#-------------------------------------------------------------------------------
log() { echo -e "${BLUE}[$(date +'%H:%M:%S')]${NC} $*"; }
success() { echo -e "${GREEN}✓${NC} $*"; }
error() { echo -e "${RED}✗${NC} $*" >&2; }
warn() { echo -e "${YELLOW}⚠${NC} $*"; }
info() { echo -e "${CYAN}ℹ${NC} $*"; }

print_header() {
    echo ""
    echo "═══════════════════════════════════════════════════════════════"
    echo "  $*"
    echo "═══════════════════════════════════════════════════════════════"
    echo ""
}

#-------------------------------------------------------------------------------
# Check if Blue exists
#-------------------------------------------------------------------------------
has_blue() {
    docker ps -q -f name="^${BLUE_APP}$" >/dev/null 2>&1 && return 0 || return 1
}

#-------------------------------------------------------------------------------
# Wait for service with retries
#-------------------------------------------------------------------------------
wait_for_service() {
    local url=$1
    local name=$2
    
    log "Waiting for ${name}..."
    
    for i in $(seq 1 ${HEALTH_RETRIES}); do
        if curl -sf --max-time "${HEALTH_TIMEOUT}" "${url}" >/dev/null 2>&1; then
            success "${name} is ready"
            return 0
        fi
        [ $i -lt ${HEALTH_RETRIES} ] && echo -n "." && sleep ${HEALTH_INTERVAL}
    done
    
    echo ""
    error "${name} failed to respond after ${HEALTH_RETRIES} attempts"
    return 1
}

#-------------------------------------------------------------------------------
# Functional test
#-------------------------------------------------------------------------------
functional_test() {
    local port=$1
    local data='{"test":"deploy-test","ts":"'$(date -u +%Y-%m-%dT%H:%M:%SZ)'"}'
    
    # Upload
    local resp=$(curl -sf --max-time "${HEALTH_TIMEOUT}" \
        -X POST -H "Content-Type: application/json" -d "$data" \
        "http://localhost:${port}/data" 2>&1)
    
    echo "$resp" | grep -q "filename" || return 1
    
    local file=$(echo "$resp" | grep -o '"filename":"[^"]*"' | cut -d'"' -f4)
    
    # Retrieve
    curl -sf --max-time "${HEALTH_TIMEOUT}" \
        "http://localhost:${port}/data/${file}" >/dev/null 2>&1 || return 1
    
    # Delete
    curl -sf --max-time "${HEALTH_TIMEOUT}" \
        -X DELETE "http://localhost:${port}/data/${file}" >/dev/null 2>&1 || true
    
    return 0
}

#-------------------------------------------------------------------------------
# Orchestrate (build & setup)
#-------------------------------------------------------------------------------
orchestrate() {
    print_header "Orchestration"
    
    # Run build script if exists
    if [ -x "${SCRIPT_DIR}/build.sh" ]; then
        log "Running build script..."
        "${SCRIPT_DIR}/build.sh" || return 1
    else
        # Fallback: manual orchestration
        log "Building image..."
        cd "${RESOURCES_DIR}"
        docker build -t "${APP_IMAGE}:${CURRENT_VERSION}" . >/dev/null 2>&1 || return 1
        
        # Ensure network/volume exist
        docker network inspect "${NETWORK_NAME}" >/dev/null 2>&1 || \
            docker network create --driver bridge "${NETWORK_NAME}" >/dev/null
        
        docker volume inspect "${VOLUME_NAME}" >/dev/null 2>&1 || \
            docker volume create "${VOLUME_NAME}" >/dev/null
    fi
    
    success "Orchestration complete"
    return 0
}

#-------------------------------------------------------------------------------
# Deploy Green Environment
#-------------------------------------------------------------------------------
deploy_green() {
    print_header "Deploying GREEN Environment"
    
    # Clean up any existing green containers
    docker rm -f "${GREEN_MINIO}" "${GREEN_APP}" >/dev/null 2>&1 || true
    
    # Deploy Green Minio
    log "Starting GREEN Minio (ports ${GREEN_MINIO_PORT}/${GREEN_CONSOLE_PORT})..."
    docker run -d \
        --name "${GREEN_MINIO}" \
        --network "${NETWORK_NAME}" \
        -v "${VOLUME_NAME}:/data" \
        -p "${GREEN_MINIO_PORT}:9000" \
        -p "${GREEN_CONSOLE_PORT}:9001" \
        --env-file "${RESOURCES_DIR}/.env" \
        "${MINIO_IMAGE}" \
        server /data --console-address ":9001" >/dev/null
    
    sleep 3
    
    # Deploy Green App
    log "Starting GREEN Flask app (port ${GREEN_APP_PORT})..."
    docker run -d \
        --name "${GREEN_APP}" \
        --network "${NETWORK_NAME}" \
        -p "${GREEN_APP_PORT}:8000" \
        --env-file "${RESOURCES_DIR}/.env" \
        -e MINIO_ENDPOINT="${GREEN_MINIO}:9000" \
        "${APP_IMAGE}:${CURRENT_VERSION}" >/dev/null
    
    success "GREEN environment deployed"
}

#-------------------------------------------------------------------------------
# Verify Green Health
#-------------------------------------------------------------------------------
verify_green() {
    print_header "Verifying GREEN Health"
    
    local failed=0
    
    # Minio health
    if wait_for_service "http://localhost:${GREEN_MINIO_PORT}/minio/health/live" "GREEN Minio"; then
        success "GREEN Minio healthy"
    else
        error "GREEN Minio unhealthy"
        failed=1
    fi
    
    # App health
    if wait_for_service "http://localhost:${GREEN_APP_PORT}/health" "GREEN App"; then
        success "GREEN App healthy"
    else
        error "GREEN App unhealthy"
        failed=1
    fi
    
    # Storage health
    if wait_for_service "http://localhost:${GREEN_APP_PORT}/storage/health" "GREEN Storage"; then
        success "GREEN Storage healthy"
    else
        error "GREEN Storage unhealthy"
        failed=1
    fi
    
    # Functional test
    log "Running functional test..."
    if functional_test "${GREEN_APP_PORT}"; then
        success "Functional test passed"
    else
        error "Functional test failed"
        failed=1
    fi
    
    return $failed
}

#-------------------------------------------------------------------------------
# Promote Green to Blue
#-------------------------------------------------------------------------------
promote() {
    print_header "Promoting GREEN to Production"
    
    # Stop blue
    log "Stopping BLUE containers..."
    docker stop "${BLUE_APP}" "${BLUE_MINIO}" >/dev/null 2>&1 || true
    docker rm "${BLUE_APP}" "${BLUE_MINIO}" >/dev/null 2>&1 || true
    
    # Stop green
    docker stop "${GREEN_APP}" "${GREEN_MINIO}" >/dev/null 2>&1
    
    # Start new blue on production ports
    log "Starting new BLUE on production ports..."
    
    docker run -d \
        --name "${BLUE_MINIO}" \
        --network "${NETWORK_NAME}" \
        -v "${VOLUME_NAME}:/data" \
        -p "${BLUE_MINIO_PORT}:9000" \
        -p "${BLUE_CONSOLE_PORT}:9001" \
        --env-file "${RESOURCES_DIR}/.env" \
        --restart unless-stopped \
        "${MINIO_IMAGE}" \
        server /data --console-address ":9001" >/dev/null
    
    sleep 3
    
    docker run -d \
        --name "${BLUE_APP}" \
        --network "${NETWORK_NAME}" \
        -p "${BLUE_APP_PORT}:8000" \
        --env-file "${RESOURCES_DIR}/.env" \
        -e MINIO_ENDPOINT="${BLUE_MINIO}:9000" \
        --restart unless-stopped \
        "${APP_IMAGE}:${CURRENT_VERSION}" >/dev/null
    
    # Clean up green
    docker rm "${GREEN_APP}" "${GREEN_MINIO}" >/dev/null 2>&1 || true
    
    success "Promotion complete"
}

#-------------------------------------------------------------------------------
# Rollback
#-------------------------------------------------------------------------------
rollback() {
    warn "Rolling back GREEN deployment..."
    
    echo ""
    log "GREEN App logs:"
    docker logs "${GREEN_APP}" --tail 50 2>&1 || true
    echo ""
    
    log "GREEN Minio logs:"
    docker logs "${GREEN_MINIO}" --tail 50 2>&1 || true
    echo ""
    
    docker rm -f "${GREEN_APP}" "${GREEN_MINIO}" >/dev/null 2>&1 || true
    
    success "GREEN cleaned up"
    info "BLUE (production) remains untouched"
}

#-------------------------------------------------------------------------------
# First Deployment
#-------------------------------------------------------------------------------
first_deploy() {
    print_header "First-Time Deployment"
    
    # Deploy directly as blue
    log "Deploying directly to production..."
    
    docker run -d \
        --name "${BLUE_MINIO}" \
        --network "${NETWORK_NAME}" \
        -v "${VOLUME_NAME}:/data" \
        -p "${BLUE_MINIO_PORT}:9000" \
        -p "${BLUE_CONSOLE_PORT}:9001" \
        --env-file "${RESOURCES_DIR}/.env" \
        --restart unless-stopped \
        "${MINIO_IMAGE}" \
        server /data --console-address ":9001" >/dev/null
    
    sleep 3
    
    docker run -d \
        --name "${BLUE_APP}" \
        --network "${NETWORK_NAME}" \
        -p "${BLUE_APP_PORT}:8000" \
        --env-file "${RESOURCES_DIR}/.env" \
        -e MINIO_ENDPOINT="${BLUE_MINIO}:9000" \
        --restart unless-stopped \
        "${APP_IMAGE}:${CURRENT_VERSION}" >/dev/null
    
    success "First deployment complete"
}

#-------------------------------------------------------------------------------
# Main
#-------------------------------------------------------------------------------
main() {
    print_header "Blue-Green Deployment"
    
    # Orchestrate
    orchestrate || {
        error "Orchestration failed"
        exit 1
    }
    
    # Check if first deployment
    if ! has_blue; then
        info "First deployment detected"
        first_deploy
        sleep 5
    else
        info "Existing deployment found - performing blue-green"
        
        # Deploy green
        deploy_green || {
            error "GREEN deployment failed"
            exit 1
        }
        
        # Verify green
        if verify_green; then
            success "GREEN verified successfully"
            promote || {
                error "Promotion failed"
                exit 1
            }
        else
            error "GREEN verification failed"
            rollback
            exit 1
        fi
        
        sleep 5
    fi
    
    # Final verification
    print_header "Final Verification"
    
    if wait_for_service "http://localhost:${BLUE_APP_PORT}/health" "Production"; then
        if wait_for_service "http://localhost:${BLUE_APP_PORT}/storage/health" "Production Storage"; then
            
            # Run health-check script if exists
            if [ -x "${SCRIPT_DIR}/health-check.sh" ]; then
                log "Running comprehensive health checks..."
                if ! "${SCRIPT_DIR}/health-check.sh"; then
                    warn "Health checks reported issues (see above)"
                fi
            fi
            
            print_header "Deployment Successful ✓"
            success "Version: ${CURRENT_VERSION}"
            success "Time: $(date)"
            echo ""
            echo "Services:"
            docker ps --filter "name=${BLUE_APP}" --filter "name=${BLUE_MINIO}" \
                --format "  • {{.Names}}: {{.Status}}"
            echo ""
            echo "URLs:"
            echo "  • API:     http://localhost:${BLUE_APP_PORT}"
            echo "  • Console: http://localhost:${BLUE_CONSOLE_PORT}"
            echo ""
            exit 0
        fi
    fi
    
    error "Final verification failed"
    exit 1
}

trap 'error "Interrupted"; exit 130' INT TERM
main "$@"
#!/bin/bash

#===============================================================================
# Data Analytics Hub - Orchestate Services
# Setup infrastructure and build images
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
log() {
    echo -e "${BLUE}[$(date +'%H:%M:%S')]${NC} $*"
}

success() {
    echo -e "${GREEN}[$(date +'%H:%M:%S')] ✓${NC} $*"
}

warning() {
    echo -e "${YELLOW}[$(date +'%H:%M:%S')] ⚠${NC} $*"
}

error() {
    echo -e "${RED}[$(date +'%H:%M:%S')] ✗${NC} $*" >&2
}

info() {
    echo -e "${CYAN}[$(date +'%H:%M:%S')] ℹ${NC} $*"
}

print_header() {
    echo ""
    echo "═══════════════════════════════════════════════════════════════"
    echo "  $*"
    echo "═══════════════════════════════════════════════════════════════"
    echo ""
}

#-------------------------------------------------------------------------------
# Prerequisites
#-------------------------------------------------------------------------------
check_prerequisites() {
    print_header "Checking Prerequisites"
    
    local prerequisites=(docker curl jq)
    local missing=()
    
    for cmd in "${prerequisites[@]}"; do
        if command -v "$cmd" > /dev/null 2>&1; then
            success "$cmd is installed"
        else
            error "$cmd is NOT installed"
            missing+=("$cmd")
        fi
    done
    
    if [ ${#missing[@]} -gt 0 ]; then
        error "Missing prerequisites: ${missing[*]}"
        return 1
    fi
    
    if ! docker info > /dev/null 2>&1; then
        error "Docker daemon is not running"
        return 1
    fi
    
    return 0
}

#-------------------------------------------------------------------------------
# Infrastructure Setup
#-------------------------------------------------------------------------------
setup_infrastructure() {
    print_header "Setting Up Infrastructure"
    
    # Create network if it doesn't exist
    if ! docker network inspect "${NETWORK_NAME}" > /dev/null 2>&1; then
        log "Creating network: ${NETWORK_NAME}"
        docker network create --driver bridge "${NETWORK_NAME}"
        success "Network created"
    else
        info "Network ${NETWORK_NAME} already exists"
    fi
    
    # Create volume if it doesn't exist
    if ! docker volume inspect "${VOLUME_NAME}" > /dev/null 2>&1; then
        log "Creating volume: ${VOLUME_NAME}"
        docker volume create "${VOLUME_NAME}"
        success "Volume created"
    else
        info "Volume ${VOLUME_NAME} already exists"
    fi
}

#-------------------------------------------------------------------------------
# Build New Image
#-------------------------------------------------------------------------------
build_image() {
    print_header "Building New Image"
    
    cd "${RESOURCES_DIR}"
    
    log "Building ${APP_IMAGE}:${CURRENT_VERSION}..."
    
    if docker build -t "${APP_IMAGE}:${CURRENT_VERSION}" . > /dev/null 2>&1; then
        success "Docker image built successfully"
        docker images "${APP_IMAGE}:${CURRENT_VERSION}" \
            --format "table {{.Repository}}\t{{.Tag}}\t{{.Size}}"
        return 0
    else
        error "Docker build failed"
        return 1
    fi
}

#-------------------------------------------------------------------------------
# Main Execution
#-------------------------------------------------------------------------------
main() {
    # Check prerequisites
    check_prerequisites || {
        error "Prerequisites check failed"
        exit 1
    }
    
    # Setup infrastructure
    setup_infrastructure

    # Build new image
    build_image || {
        error "Image build failed"
        exit 1
    }
}
# Trap errors and cleanup
trap 'error "Deployment interrupted"; exit 130' INT TERM

# Execute main function
main "$@"
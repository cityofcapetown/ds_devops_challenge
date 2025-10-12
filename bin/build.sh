#!/bin/bash

#===============================================================================
# Data Analytics Hub - Orchestrate Services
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
readonly MINIO_IMAGE="minio/minio"
readonly MINIO_TAG="latest"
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
    
    success "All prerequisites met"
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
    
    success "Infrastructure setup complete"
}

#-------------------------------------------------------------------------------
# Build App Image
#-------------------------------------------------------------------------------
build_app_image() {
    print_header "Building Application Image"
    
    # Check if Dockerfile exists
    if [ ! -f "${RESOURCES_DIR}/Dockerfile" ]; then
        error "Dockerfile not found at ${RESOURCES_DIR}/Dockerfile"
        return 1
    fi
    
    cd "${RESOURCES_DIR}"
    
    log "Building ${APP_IMAGE}:${CURRENT_VERSION}..."
    
    if docker build -t "${APP_IMAGE}:${CURRENT_VERSION}" .; then
        success "Docker image built successfully"
        echo ""
        docker images "${APP_IMAGE}:${CURRENT_VERSION}" \
            --format "table {{.Repository}}\t{{.Tag}}\t{{.Size}}\t{{.CreatedAt}}"
        echo ""
        return 0
    else
        error "Docker build failed"
        return 1
    fi
}

#-------------------------------------------------------------------------------
# Pull Minio Image
#-------------------------------------------------------------------------------
pull_minio_image() {
    print_header "Managing Minio Image"
    
    local full_image="${MINIO_IMAGE}:${MINIO_TAG}"
    
    # Check if image already exists locally
    if docker images --format "{{.Repository}}:{{.Tag}}" | grep -q "^${full_image}$"; then
        info "Minio image ${full_image} already exists locally"
        
        # Show current image details
        docker images "${MINIO_IMAGE}" --filter "reference=${MINIO_IMAGE}:${MINIO_TAG}" \
            --format "table {{.Repository}}\t{{.Tag}}\t{{.Size}}\t{{.CreatedAt}}"
        
        # Ask if user wants to update
        log "Checking for newer version..."
        
        # Try to pull latest (this will only download if newer version exists)
        if docker pull "${full_image}"; then
            success "Minio image is up to date"
        else
            warning "Could not check for updates, using existing image"
        fi
    else
        # Image doesn't exist, pull it
        log "Pulling ${full_image}..."
        
        if docker pull "${full_image}"; then
            success "Minio image pulled successfully"
            echo ""
            docker images "${MINIO_IMAGE}" --filter "reference=${MINIO_IMAGE}:${MINIO_TAG}" \
                --format "table {{.Repository}}\t{{.Tag}}\t{{.Size}}\t{{.CreatedAt}}"
            echo ""
            return 0
        else
            error "Failed to pull Minio image"
            return 1
        fi
    fi
    
    return 0
}

#-------------------------------------------------------------------------------
# Display Summary
#-------------------------------------------------------------------------------
show_summary() {
    print_header "Orchestration Summary"
    
    echo "Available Images:"
    echo ""
    docker images --filter "reference=${APP_IMAGE}:${CURRENT_VERSION}" \
        --filter "reference=${MINIO_IMAGE}:${MINIO_TAG}" \
        --format "table {{.Repository}}\t{{.Tag}}\t{{.Size}}\t{{.CreatedAt}}"
    echo ""
    
    echo "Docker Resources:"
    echo ""
    echo "Network:"
    docker network ls --filter "name=${NETWORK_NAME}" \
        --format "  • {{.Name}} ({{.Driver}})"
    echo ""
    echo "Volume:"
    docker volume ls --filter "name=${VOLUME_NAME}" \
        --format "  • {{.Name}} ({{.Driver}})"
    echo ""
    
    info "Ready to deploy with:"
    echo "  ./bin/deploy.sh"
    echo "  or"
    echo "  make deploy"
    echo ""
}

#-------------------------------------------------------------------------------
# Main Execution
#-------------------------------------------------------------------------------
main() {
    print_header "Data Analytics Hub - Orchestration"
    
    # Check prerequisites
    check_prerequisites || {
        error "Prerequisites check failed"
        exit 1
    }
    
    # Setup infrastructure
    setup_infrastructure || {
        error "Infrastructure setup failed"
        exit 1
    }

    # Pull Minio image first (external dependency)
    pull_minio_image || {
        error "Failed to pull Minio image"
        exit 1
    }

    # Build app image
    build_app_image || {
        error "Failed to build application image"
        exit 1
    }

    # Show summary
    show_summary
    
    success "Orchestration complete!"
    exit 0
}

# Trap errors and cleanup
trap 'error "Orchestration interrupted"; exit 130' INT TERM

# Execute main function
main "$@"
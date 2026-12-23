#!/bin/sh
set -euo pipefail

FEDORA_MAJOR_VERSION="${FEDORA_MAJOR_VERSION:-45}"
DESKTOP_BASE_IMAGE="ghcr.io/ublue-os/base-main:latest-20261211"
AKMODS_NVIDIA_IMAGE="ghcr.io/ublue-os/akmods-nvidia-open:main-45-7.3.8-300.fc45.x86_64"

build_variant() {
    local name=$1 base=$2 nvidia=$3 desktop=$4
    local image="paddlefish-os-${name}"
    echo "Building ${name} (Fedora ${FEDORA_MAJOR_VERSION}, nvidia=${nvidia}, desktop=${desktop})..."
    podman build \
        --build-arg "FEDORA_MAJOR_VERSION=${FEDORA_MAJOR_VERSION}" \
        --build-arg "BASE_IMAGE=${base}" \
        --build-arg "AKMODS_NVIDIA_IMAGE=${AKMODS_NVIDIA_IMAGE}" \
        --build-arg "BUILD_NVIDIA=${nvidia}" \
        --build-arg "BUILD_DESKTOP=${desktop}" \
        -f Containerfile \
        -t "${image}:latest" \
        .
    echo "Built ${image}:latest"
}

case "${1:-all}" in
    desktop)
        build_variant desktop "${DESKTOP_BASE_IMAGE}" N Y
        ;;
    desktop-nvidia)
        build_variant desktop-nvidia "${DESKTOP_BASE_IMAGE}" Y Y
        ;;
    server)
        build_variant server "quay.io/fedora/fedora-bootc:${FEDORA_MAJOR_VERSION}" N N
        ;;
    all)
        build_variant desktop         "${DESKTOP_BASE_IMAGE}" N Y
        build_variant desktop-nvidia  "${DESKTOP_BASE_IMAGE}" Y Y
        build_variant server          "quay.io/fedora/fedora-bootc:${FEDORA_MAJOR_VERSION}" N N
        ;;
    *)
        echo "Unknown variant: $1 (available: desktop, desktop-nvidia, server, all)"
        exit 1
        ;;
esac

#!/bin/sh
set -euo pipefail

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
. "${SCRIPT_DIR}/versions.env"

repo_root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)

# GHCR owner baked into the OS images for the installed paddlefish-dev runner.
# Defaults to the repository's origin; override with $PADDLEFISH_DEV_OWNER.
owner="${PADDLEFISH_DEV_OWNER:-}"
if [ -z "$owner" ] && command -v git >/dev/null 2>&1 \
    && url=$(git -C "$repo_root" remote get-url origin 2>/dev/null); then
    owner=$(printf '%s' "$url" | sed -E 's#^.*github\.com[:/]([^/]+)/.*$#\1#')
fi
owner=$(printf '%s' "$owner" | tr '[:upper:]' '[:lower:]')
case "$owner" in
    ""|*[!a-z0-9-]*)
        echo "Cannot determine GHCR owner; set PADDLEFISH_DEV_OWNER (lowercase GitHub owner)" >&2
        exit 1
        ;;
esac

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
        --build-arg "PADDLEFISH_DEV_OWNER=${owner}" \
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
        build_variant server "${SERVER_BASE_IMAGE}" N N
        ;;
    all)
        build_variant desktop         "${DESKTOP_BASE_IMAGE}" N Y
        build_variant desktop-nvidia  "${DESKTOP_BASE_IMAGE}" Y Y
        build_variant server          "${SERVER_BASE_IMAGE}" N N
        ;;
    *)
        echo "Unknown variant: $1 (available: desktop, desktop-nvidia, server, all)"
        exit 1
        ;;
esac

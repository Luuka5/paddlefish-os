#!/bin/sh
set -euo pipefail

AKMODNV_PATH=/tmp/akmods-nv-rpms

source "${AKMODNV_PATH}"/kmods/nvidia-vars

dnf5 config-manager setopt fedora-multimedia.enabled=0

KERNEL_VERSION="$(rpm -q --queryformat='%{evr}.%{arch}' kernel-core)"

KMOD_RPM="${AKMODNV_PATH}/kmods/kmod-nvidia-${KERNEL_VERSION}-${NVIDIA_AKMOD_VERSION}.${DIST_ARCH}.rpm"
if [ ! -f "${KMOD_RPM}" ]; then
    echo "Error: kmod RPM for kernel-core ${KERNEL_VERSION} not found: ${KMOD_RPM}" >&2
    echo "Available kmod RPMs:" >&2
    ls -1 "${AKMODNV_PATH}"/kmods/kmod-nvidia-*.rpm >&2 || true
    exit 1
fi

NVIDIA_RPMS=(
    "${AKMODNV_PATH}"/nvidia/*."$(rpm -E '%{_arch}')".rpm
    "${AKMODNV_PATH}"/nvidia/*.noarch.rpm
    nvidia-container-toolkit
    egl-wayland
    libva-nvidia-driver
    "${KMOD_RPM}"
    "${AKMODNV_PATH}"/nvidia/*.i686.rpm
)
dnf5 install -y "${NVIDIA_RPMS[@]}"

#!/bin/sh
set -euo pipefail

AKMODNV_PATH=/tmp/akmods-nv-rpms

source "${AKMODNV_PATH}"/kmods/nvidia-vars

dnf5 config-manager setopt fedora-multimedia.enabled=0

KERNEL_VERSION="$(rpm -q --queryformat='%{evr}.%{arch}' kernel-core)"

NVIDIA_RPMS=(
    "${AKMODNV_PATH}"/nvidia/*."$(rpm -E '%{_arch}')".rpm
    "${AKMODNV_PATH}"/nvidia/*.noarch.rpm
    nvidia-container-toolkit
    egl-wayland
    libva-nvidia-driver
    "${AKMODNV_PATH}"/kmods/kmod-nvidia-"${KERNEL_VERSION}"-"${NVIDIA_AKMOD_VERSION}"."${DIST_ARCH}".rpm
    "${AKMODNV_PATH}"/nvidia/*.i686.rpm
)
dnf5 install -y "${NVIDIA_RPMS[@]}"

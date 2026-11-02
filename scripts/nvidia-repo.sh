#!/bin/sh
set -euo pipefail

AKMODNV_PATH=/tmp/akmods-nv-rpms

dnf5 config-manager setopt fedora-cisco-openh264.enabled=0

dnf5 install -y "${AKMODNV_PATH}"/ublue-os/ublue-os-nvidia-addons-*.rpm

dnf5 config-manager setopt fedora-nvidia*.enabled=1 nvidia-container-toolkit.enabled=1

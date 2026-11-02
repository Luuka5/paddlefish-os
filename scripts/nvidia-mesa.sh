#!/bin/sh
set -euo pipefail

dnf5 distro-sync -y --repo=fedora --repo=updates \
    mesa-dri-drivers mesa-filesystem mesa-libEGL mesa-libGL mesa-libgbm mesa-vulkan-drivers
dnf5 install -y --repo=fedora --repo=updates \
    mesa-dri-drivers.i686 mesa-filesystem.i686 mesa-libEGL.i686 \
    mesa-libGL.i686 mesa-libgbm.i686 mesa-vulkan-drivers.i686

#!/bin/sh
set -euo pipefail

dnf5 install -y flatpak
dnf5 clean all
rm -rf /var/lib/flatpak

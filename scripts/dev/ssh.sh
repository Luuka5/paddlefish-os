#!/bin/sh
set -euo pipefail

dnf5 install -y \
    openssh-server \
    openssh-clients
dnf5 clean all

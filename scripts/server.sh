#!/bin/sh
set -euo pipefail

dnf5 install -y openssh-server
dnf5 clean all

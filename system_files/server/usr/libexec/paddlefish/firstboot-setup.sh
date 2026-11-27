#!/bin/sh
set -euo pipefail

. /usr/libexec/paddlefish/firstboot-user.sh

ensure_user
finish_firstboot

printf '\nAccount %s is ready.\n' "$PADDLEFISH_USER"

#!/bin/sh
set -euo pipefail

. /usr/libexec/paddlefish/firstboot-user.sh

ensure_user

cat > /etc/greetd/config.toml <<EOF
[terminal]
vt = 1

[default_session]
command = "/usr/libexec/paddlefish/niri-session"
user = "$PADDLEFISH_USER"

[initial_session]
command = "/usr/libexec/paddlefish/niri-session"
user = "$PADDLEFISH_USER"
EOF

systemctl enable greetd.service
finish_firstboot

echo "Setup complete. Rebooting into your session..."
systemctl reboot

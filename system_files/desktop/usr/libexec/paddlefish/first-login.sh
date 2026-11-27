#!/bin/sh
set -eu

systemctl --user enable --now pipewire.socket pipewire-pulse.socket wireplumber.service
systemctl --user enable shikane.service mako.service

mkdir -p "$HOME/.local/state/paddlefish"
: > "$HOME/.local/state/paddlefish/user-presets.done"

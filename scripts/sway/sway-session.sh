#!/bin/bash
# Session entry for GDM: sets Wayland env, rotates log, starts sway on NVIDIA.
export XDG_CURRENT_DESKTOP=sway
export XDG_SESSION_TYPE=wayland
export XDG_SESSION_DESKTOP=sway
export GTK_THEME=Material-Black-Mango
export QT_QPA_PLATFORM="wayland;xcb"
export ELECTRON_OZONE_PLATFORM_HINT=auto

mkdir -p "$HOME/.local/state/sway"
log="$HOME/.local/state/sway/sway.log"
[ -f "$log" ] && mv -f "$log" "$log.old"
exec sway --unsupported-gpu "$@" >"$log" 2>&1

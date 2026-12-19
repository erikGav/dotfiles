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
# Run sway as a child (no exec) so the session env it pushed into systemd/D-Bus
# can be cleared afterwards; otherwise a surviving user manager would hand dead
# WAYLAND_DISPLAY/SWAYSOCK to a later i3 login.
sway --unsupported-gpu "$@" >"$log" 2>&1
rc=$?
systemctl --user unset-environment WAYLAND_DISPLAY SWAYSOCK XDG_CURRENT_DESKTOP XDG_SESSION_TYPE XDG_SESSION_DESKTOP || true
dbus-update-activation-environment --systemd WAYLAND_DISPLAY= SWAYSOCK= XDG_CURRENT_DESKTOP= XDG_SESSION_TYPE= || true
exit $rc

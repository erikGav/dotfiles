#!/bin/bash
# Session entry for GDM: sets Wayland env, rotates log, starts sway on NVIDIA.
export XDG_CURRENT_DESKTOP=sway
export XDG_SESSION_TYPE=wayland
export XDG_SESSION_DESKTOP=sway
export GTK_THEME=Material-Black-Mango
export QT_QPA_PLATFORM="wayland;xcb"
export ELECTRON_OZONE_PLATFORM_HINT=auto
# ibus is not used in sway
unset GTK_IM_MODULE QT_IM_MODULE CLUTTER_IM_MODULE XMODIFIERS

mkdir -p "$HOME/.local/state/sway"
log="$HOME/.local/state/sway/sway.log"
[ -f "$log" ] && mv -f "$log" "$log.old"
# Run sway as a child (no exec) so the session env it pushed into systemd/D-Bus
# can be cleared afterwards; otherwise a surviving user manager would hand dead
# WAYLAND_DISPLAY/SWAYSOCK to a later i3 login. Signals are forwarded to sway.
# (non-interactive bash starts async jobs with INT/QUIT ignored; reset them)
env --default-signal=INT,QUIT sway --unsupported-gpu "$@" >"$log" 2>&1 &
pid=$!
trap 'kill -TERM "$pid" 2>/dev/null' TERM HUP INT
wait "$pid"; rc=$?
if [ "$rc" -gt 128 ] && kill -0 "$pid" 2>/dev/null; then
    wait "$pid"; rc=$?
fi
trap - TERM HUP INT
dbus-update-activation-environment --systemd DISPLAY= WAYLAND_DISPLAY= SWAYSOCK= XDG_CURRENT_DESKTOP= XDG_SESSION_TYPE= GTK_THEME= || true
systemctl --user unset-environment DISPLAY WAYLAND_DISPLAY SWAYSOCK XDG_CURRENT_DESKTOP XDG_SESSION_TYPE XDG_SESSION_DESKTOP GTK_THEME || true
exit "$rc"

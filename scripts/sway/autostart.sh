#!/bin/bash
# Sway session autostart. Skipped entirely in nested (test) sessions.
[ "${SWAY_NESTED:-}" = "1" ] && exit 0

# Push the sway env into systemd/D-Bus and restart portals that may still hold a
# previous (e.g. i3) session's env. Synchronous, before any app launches.
# Failures (missing/failed units or tools) must never abort autostart.
systemctl --user import-environment DISPLAY WAYLAND_DISPLAY SWAYSOCK XDG_CURRENT_DESKTOP XDG_SESSION_TYPE GTK_THEME || true
dbus-update-activation-environment --systemd DISPLAY WAYLAND_DISPLAY SWAYSOCK XDG_CURRENT_DESKTOP=sway XDG_SESSION_TYPE=wayland GTK_THEME || true
timeout "${SWAY_PORTAL_RESTART_TIMEOUT:-20}" systemctl --user restart xdg-desktop-portal xdg-desktop-portal-gtk xdg-desktop-portal-wlr || true

# The USB DAC's hardware PCM control is not driven by PipeWire, and the GDM greeter
# leaves it at -18 dB. Reset it to max. Must never abort autostart.
if command -v amixer >/dev/null 2>&1; then
    dac_idx=$(awk '/USB HIFI Audio/ {print $1; exit}' "${ASOUND_CARDS:-/proc/asound/cards}" 2>/dev/null)
    if [ -n "$dac_idx" ]; then
        amixer -q -c "$dac_idx" sset PCM 100% || true
    fi
fi

DEJA_DUP_MONITOR="${DEJA_DUP_MONITOR:-/usr/libexec/deja-dup/deja-dup-monitor}"

cmds=(
    "nm-applet --indicator"
    "blueman-applet"
    "update-notifier"
    "$DEJA_DUP_MONITOR"
    "xdg-user-dirs-gtk-update"
    "gammastep -m wayland"
    "brave-browser"
    "$HOME/dotfiles/scripts/i3/slack-work-hours.sh"
)

for c in "${cmds[@]}"; do
    # shellcheck disable=SC2086
    set -- $c
    command -v "$1" >/dev/null 2>&1 || continue
    setsid -f "$@" >/dev/null 2>&1
done

# Volume to 100% after audio is up
if command -v pactl >/dev/null 2>&1; then
    setsid -f bash -c 'sleep 3; pactl set-sink-volume @DEFAULT_SINK@ 100%' >/dev/null 2>&1
fi
exit 0

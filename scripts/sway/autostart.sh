#!/bin/bash
# Sway session autostart. Skipped entirely in nested (test) sessions.
[ "${SWAY_NESTED:-}" = "1" ] && exit 0

DEJA_DUP_MONITOR="${DEJA_DUP_MONITOR:-/usr/libexec/deja-dup/deja-dup-monitor}"

cmds=(
    "nm-applet --indicator"
    "blueman-applet"
    "update-notifier"
    "$DEJA_DUP_MONITOR"
    "remmina -i"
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

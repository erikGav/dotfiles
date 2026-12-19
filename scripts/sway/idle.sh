#!/bin/bash
# Lock after 10 min, outputs off after 15 min, lock before sleep.
[ "${SWAY_NESTED:-}" = "1" ] && exit 0

# Idle is being (re)started: clear any stale "disabled" mirror from a previous session
rm -f "${XDG_STATE_HOME:-$HOME/.local/state}/sway/idle_disabled"

LOCK="swaylock -f -i $HOME/dotfiles/scripts/misc/locked.png"

exec swayidle -w \
    timeout 600 "$LOCK" \
    timeout 900 'swaymsg "output * power off"' \
        resume 'swaymsg "output * power on"' \
    before-sleep "$LOCK" \
    lock "$LOCK"

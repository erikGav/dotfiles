#!/bin/bash
# Toggle based on whether swayidle is actually running; the state file is
# only a mirror (it survives logout, so it is never trusted on its own).
STATE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/sway/idle_disabled"
mkdir -p "$(dirname "$STATE_FILE")"
DIR="$(dirname "$(readlink -f "$0")")"

if pgrep -x swayidle >/dev/null; then
    pkill -x swayidle
    touch "$STATE_FILE"
    notify-send -t 1300 "Screen Lock" "Disabled ⛔"
else
    setsid -f "$DIR/idle.sh" >/dev/null 2>&1
    rm -f "$STATE_FILE"
    notify-send -t 1300 "Screen Lock" "Enabled ✅"
fi

#!/bin/bash
STATE_FILE="$HOME/.lock_disabled_state"
DIR="$(dirname "$(readlink -f "$0")")"

if [ -f "$STATE_FILE" ]; then
    # Currently disabled -> enable
    setsid -f "$DIR/idle.sh" >/dev/null 2>&1
    rm "$STATE_FILE"
    notify-send -t 1300 "Screen Lock" "Enabled ✅"
else
    pkill -x swayidle
    touch "$STATE_FILE"
    notify-send -t 1300 "Screen Lock" "Disabled ⛔"
fi

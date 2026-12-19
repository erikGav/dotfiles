#!/bin/bash
# Stub-based tests for scripts/sway/*. Starts nothing real, uses temp HOME/PATH.
SRC="$(dirname "$(readlink -f "$0")")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0

mkstubs() {
    rm -rf "$T/bin" "$T/home"
    mkdir -p "$T/bin" "$T/home/dotfiles/scripts/i3"
    : > "$T/log"
    local n
    for n in swayidle grim slurp wl-copy notify-send gammastep pgrep pkill pactl \
             nm-applet blueman-applet update-notifier remmina xdg-user-dirs-gtk-update \
             brave-browser deja-dup-monitor; do
        printf '#!/bin/bash\necho "%s $*" >> "$LOG"\n' "$n" > "$T/bin/$n"
    done
    # stateful: swayidle creates $T/running, pkill removes it, pgrep reports it
    printf '#!/bin/bash\necho "swayidle $*" >> "$LOG"; touch "$T_RUN"\n' > "$T/bin/swayidle"
    printf '#!/bin/bash\necho "pkill $*" >> "$LOG"; rm -f "$T_RUN"\n' > "$T/bin/pkill"
    printf '#!/bin/bash\necho "pgrep $*" >> "$LOG"; [ -e "$T_RUN" ]\n' > "$T/bin/pgrep"
    printf '#!/bin/bash\n:\n' > "$T/bin/sleep"
    # setsid -f: log, then run the command detached (it is itself a logging stub)
    printf '#!/bin/bash\necho "setsid $*" >> "$LOG"\nshift\n"$@" >/dev/null 2>&1 &\n' > "$T/bin/setsid"
    printf '#!/bin/bash\necho "slack-work-hours.sh" >> "$LOG"\n' > "$T/home/dotfiles/scripts/i3/slack-work-hours.sh"
    chmod +x "$T"/bin/* "$T/home/dotfiles/scripts/i3/slack-work-hours.sh"
}

run() { # run script with env; usage: run script [args]
    local s=$1; shift
    HOME="$T/home" LOG="$T/log" T_RUN="$T/running" PATH="$T/bin:${BASEPATH:-$PATH}" \
        DEJA_DUP_MONITOR="$T/bin/deja-dup-monitor" /bin/bash "$SRC/$s" "$@"
}

check() { # check desc cmd...
    local d=$1; shift
    if "$@"; then pass=$((pass+1)); echo "PASS $d"; else fail=$((fail+1)); echo "FAIL $d"; fi
}
logged() { grep -qF -- "$1" "$T/log"; }
notlogged() { ! grep -qF -- "$1" "$T/log"; }
logempty() { [ ! -s "$T/log" ]; }
settle() { command sleep 0.4; }

mkstubs; SWAY_NESTED=1 run autostart.sh; settle
check "nested autostart starts nothing" logempty
mkstubs; SWAY_NESTED=1 run idle.sh; settle
check "nested idle starts nothing" logempty

mkstubs; run autostart.sh; rc=$?; settle
check "autostart exit 0" test $rc -eq 0
for p in "nm-applet --indicator" "blueman-applet" "update-notifier" "deja-dup-monitor" \
         "remmina -i" "xdg-user-dirs-gtk-update" "gammastep -m wayland" "brave-browser" \
         "slack-work-hours.sh" "pactl set-sink-volume @DEFAULT_SINK@ 100%"; do
    check "autostart logs: $p" logged "$p"
done

# Minimal system PATH so the real remmina/brave/etc. can never be found or started
mkdir -p "$T/sys"; for b in dirname readlink date mkdir touch rm cat; do ln -sf "$(command -v $b)" "$T/sys/$b"; done
mkstubs; rm "$T/bin/remmina"; BASEPATH="$T/sys" run autostart.sh; rc=$?; settle
check "autostart without remmina exits 0" test $rc -eq 0
check "autostart without remmina skips it" notlogged "remmina"
check "autostart without remmina still starts brave" logged "brave-browser"

mkstubs; run idle.sh; settle
for p in "swayidle -w" "timeout 600" "timeout 900" "before-sleep" "lock" "locked.png"; do
    check "idle logs: $p" logged "$p"
done

starts() { grep -c 'setsid -f .*idle.sh' "$T/log"; }
running() { [ -e "$T/running" ]; }
state() { [ -f "$T/home/.lock_disabled_state" ]; }

# running -> toggle once: disabled
mkstubs; touch "$T/running"; run toggle-idle.sh; settle
check "toggle-idle 1: state file created" state
check "toggle-idle 1: pkill -x swayidle" logged "pkill -x swayidle"
check "toggle-idle 1: swayidle stopped" test ! -e "$T/running"
check "toggle-idle 1: notified" logged "notify-send -t 1300 Screen Lock Disabled"
# toggle twice from running: exactly one start, state absent, running
run toggle-idle.sh; settle
check "toggle-idle 2: state file removed" test ! -f "$T/home/.lock_disabled_state"
check "toggle-idle 2: idle.sh started once" test "$(starts)" -eq 1
check "toggle-idle 2: swayidle running" running
check "toggle-idle 2: notified" logged "notify-send -t 1300 Screen Lock Enabled"
# already running with stale state file: must not start a second one
mkstubs; touch "$T/running" "$T/home/.lock_disabled_state"; run toggle-idle.sh; settle
check "stale state + running: toggle disables" test ! -e "$T/running"
check "stale state + running: no start" test "$(starts)" -eq 0
check "stale state + running: state consistent" state
check "stale state + running: notified Disabled" logged "Screen Lock Disabled"
# dead swayidle, state file absent: toggle enables (starts one)
mkstubs; run toggle-idle.sh; settle
check "dead swayidle: starts one" test "$(starts)" -eq 1
check "dead swayidle: running, no state" running
# idle.sh clears a stale state file
mkstubs; touch "$T/home/.lock_disabled_state"; run idle.sh; settle
check "idle.sh clears stale state file" test ! -f "$T/home/.lock_disabled_state"

mkstubs; printf '#!/bin/bash\necho "slurp" >> "$LOG"; exit 1\n' > "$T/bin/slurp"
run screenshot.sh area; rc=$?
check "screenshot area cancelled exits 0" test $rc -eq 0
check "screenshot area cancelled: no grim" notlogged "grim"
check "screenshot area cancelled: no wl-copy" notlogged "wl-copy"

mkstubs; printf '#!/bin/bash\necho "slurp" >> "$LOG"; echo "1,2 3x4"\n' > "$T/bin/slurp"
run screenshot.sh area; rc=$?
check "screenshot area ok" test $rc -eq 0
check "screenshot area: grim -g" logged "grim -g 1,2 3x4 -"
check "screenshot area: wl-copy" logged "wl-copy"

mkstubs; run screenshot.sh full
check "screenshot full path" grep -Eq "^grim $T/home/Pictures/Screenshots/[0-9-]+_[0-9-]+\.png\$" "$T/log"
check "screenshot full dir created" test -d "$T/home/Pictures/Screenshots"

mkstubs; printf '#!/bin/bash\necho "pgrep $*" >> "$LOG"; exit 1\n' > "$T/bin/pgrep"
XDG_CURRENT_DESKTOP=sway DESKTOP_SESSION=sway GDMSESSION=sway run toggle-nightlight.sh; settle
check "nightlight starts gammastep" logged "gammastep -m wayland"

check "powermenu has swaymsg exit once" test "$(grep -c 'swaymsg exit' "$SRC/powermenu.sh")" -eq 1
check "powermenu has no i3-msg" test "$(grep -c 'i3-msg' "$SRC/powermenu.sh")" -eq 0

echo "passed=$pass failed=$fail"
[ "$fail" -eq 0 ]

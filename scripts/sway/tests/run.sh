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
             brave-browser deja-dup-monitor xclip systemctl dbus-update-activation-environment amixer; do
        printf '#!/bin/bash\necho "%s $*" >> "$LOG"\n' "$n" > "$T/bin/$n"
    done
    # stateful: swayidle creates $T/running, pkill removes it, pgrep reports it
    printf '#!/bin/bash\necho "swayidle $*" >> "$LOG"; touch "$T_RUN"\n' > "$T/bin/swayidle"
    printf '#!/bin/bash\necho "pkill $*" >> "$LOG"; rm -f "$T_RUN"\n' > "$T/bin/pkill"
    printf '#!/bin/bash\necho "pgrep $*" >> "$LOG"; [ -e "$T_RUN" ]\n' > "$T/bin/pgrep"
    printf '#!/bin/bash\n:\n' > "$T/bin/sleep"
    # timeout: log, then run the real one by absolute path
    printf '#!/bin/bash\necho "timeout $*" >> "$LOG"\nexec %s "$@"\n' "$(command -v timeout)" > "$T/bin/timeout"
    # setsid -f: log, then run the command detached (it is itself a logging stub)
    printf '#!/bin/bash\necho "setsid $*" >> "$LOG"\nshift\n"$@" >/dev/null 2>&1 &\n' > "$T/bin/setsid"
    printf '#!/bin/bash\necho "slack-work-hours.sh" >> "$LOG"\n' > "$T/home/dotfiles/scripts/i3/slack-work-hours.sh"
    chmod +x "$T"/bin/* "$T/home/dotfiles/scripts/i3/slack-work-hours.sh"
}

run() { # run script with env; usage: run script [args]
    local s=$1; shift
    ASOUND_CARDS="${ASOUND_CARDS:-$T/nocards}" HOME="$T/home" LOG="$T/log" T_RUN="$T/running" PATH="$T/bin:${BASEPATH:-$PATH}" \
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
         "xdg-user-dirs-gtk-update" "gammastep -m wayland" "brave-browser" \
         "slack-work-hours.sh" "pactl set-sink-volume @DEFAULT_SINK@ 100%"; do
    check "autostart logs: $p" logged "$p"
done
check "autostart does not launch remmina" notlogged "remmina"

# Portal/env refresh must run before any app launch
lineof() { grep -nF -- "$1" "$T/log" | head -1 | cut -d: -f1; }
before() { local a b; a=$(lineof "$1"); b=$(lineof "$2"); [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ]; }
mkstubs; run autostart.sh; settle
check "autostart: systemctl import-environment" logged "systemctl --user import-environment DISPLAY WAYLAND_DISPLAY SWAYSOCK XDG_CURRENT_DESKTOP XDG_SESSION_TYPE GTK_THEME"
check "autostart: dbus-update-activation-environment" logged "dbus-update-activation-environment --systemd DISPLAY WAYLAND_DISPLAY SWAYSOCK XDG_CURRENT_DESKTOP=sway XDG_SESSION_TYPE=wayland GTK_THEME"
check "autostart: portal restart" logged "systemctl --user restart xdg-desktop-portal xdg-desktop-portal-gtk xdg-desktop-portal-wlr"
check "autostart: import before dbus-update" before "import-environment" "dbus-update-activation-environment"
check "autostart: dbus-update before restart" before "dbus-update-activation-environment" "restart xdg-desktop-portal"
check "autostart: restart before nm-applet" before "restart xdg-desktop-portal" "nm-applet"
check "autostart: restart before brave" before "restart xdg-desktop-portal" "brave-browser"
mkstubs; SWAY_NESTED=1 run autostart.sh; settle
check "nested autostart: no systemctl" notlogged "systemctl"
check "nested autostart: no dbus-update" notlogged "dbus-update-activation-environment"
mkstubs; run autostart.sh; settle
check "autostart: restart wrapped in timeout 20" logged "timeout 20 systemctl --user restart xdg-desktop-portal"
mkstubs; printf '#!/bin/bash\necho "systemctl $*" >> "$LOG"; case "$*" in *restart*) /bin/sleep 5;; esac\n' > "$T/bin/systemctl"
SWAY_PORTAL_RESTART_TIMEOUT=1 run autostart.sh; rc=$?; settle
check "hanging restart: exit 0" test $rc -eq 0
check "hanging restart: timeout 1 used" logged "timeout 1 systemctl --user restart"
check "hanging restart: brave still launched" logged "brave-browser"
mkstubs; printf '#!/bin/bash\necho "systemctl $*" >> "$LOG"; exit 1\n' > "$T/bin/systemctl"
run autostart.sh; rc=$?; settle
check "failing systemctl: exit 0" test $rc -eq 0
check "failing systemctl: restart attempted" logged "restart xdg-desktop-portal"
check "failing systemctl: brave still launched" logged "brave-browser"
check "failing systemctl: slack-work-hours still launched" logged "slack-work-hours.sh"

# Minimal system PATH so the real blueman/brave/etc. can never be found or started
mkdir -p "$T/sys"; for b in dirname readlink date mkdir touch rm cat; do ln -sf "$(command -v $b)" "$T/sys/$b"; done
mkstubs; rm "$T/bin/blueman-applet"; BASEPATH="$T/sys" run autostart.sh; rc=$?; settle
check "autostart without blueman exits 0" test $rc -eq 0
check "autostart without blueman skips it" notlogged "blueman-applet"
check "autostart without blueman still starts brave" logged "brave-browser"

# USB DAC volume reset (never the real amixer; cards file is faked)
printf ' 0 [PCH            ]: HDA-Intel - HDA Intel PCH\n                      HDA Intel PCH at 0xf7e00000\n 1 [Audio          ]: USB-Audio - USB HIFI Audio\n                      Feixiang USB HIFI Audio at usb-0000:00:14.0-1\n' > "$T/cards"
printf ' 0 [PCH            ]: HDA-Intel - HDA Intel PCH\n' > "$T/cards_none"
mkstubs; ASOUND_CARDS="$T/cards" run autostart.sh; rc=$?; settle
check "dac: exit 0" test $rc -eq 0
check "dac: amixer sets PCM 100% on card 1" logged "amixer -q -c 1 sset PCM 100%"
check "dac: amixer before brave" before "amixer" "brave-browser"
check "dac: restart before amixer" before "restart xdg-desktop-portal" "amixer"
mkstubs; ASOUND_CARDS="$T/cards_none" run autostart.sh; rc=$?; settle
check "no dac: exit 0" test $rc -eq 0
check "no dac: amixer not called" notlogged "amixer"
check "no dac: brave still launched" logged "brave-browser"
mkstubs; ASOUND_CARDS="$T/cards" SWAY_NESTED=1 run autostart.sh; settle
check "nested dac: nothing called" logempty
mkstubs; printf '#!/bin/bash\necho "amixer $*" >> "$LOG"; exit 1\n' > "$T/bin/amixer"
ASOUND_CARDS="$T/cards" run autostart.sh; rc=$?; settle
check "failing amixer: exit 0" test $rc -eq 0
check "failing amixer: attempted" logged "amixer -q -c 1 sset PCM 100%"
check "failing amixer: brave still launched" logged "brave-browser"

mkstubs; run idle.sh; settle
for p in "swayidle -w" "timeout 600" "timeout 900" "before-sleep" "lock" "locked.png"; do
    check "idle logs: $p" logged "$p"
done

starts() { grep -c 'setsid -f .*idle.sh' "$T/log"; }
running() { [ -e "$T/running" ]; }
SD="$T/home/.local/state/sway"
state() { [ -f "$SD/idle_disabled" ]; }
i3state() { [ -e "$T/home/.lock_disabled_state" ]; }

# running -> toggle once: disabled
mkstubs; touch "$T/running"; run toggle-idle.sh; settle
check "toggle-idle 1: state file created" state
check "toggle-idle 1: pkill -x swayidle" logged "pkill -x swayidle"
check "toggle-idle 1: swayidle stopped" test ! -e "$T/running"
check "toggle-idle 1: notified" logged "notify-send -t 1300 Screen Lock Disabled"
# toggle twice from running: exactly one start, state absent, running
run toggle-idle.sh; settle
check "toggle-idle 2: state file removed" test ! -f "$SD/idle_disabled"
check "toggle-idle 2: idle.sh started once" test "$(starts)" -eq 1
check "toggle-idle 2: swayidle running" running
check "toggle-idle 2: notified" logged "notify-send -t 1300 Screen Lock Enabled"
# already running with stale state file: must not start a second one
mkstubs; mkdir -p "$SD"; touch "$T/running" "$SD/idle_disabled"; run toggle-idle.sh; settle
check "stale state + running: toggle disables" test ! -e "$T/running"
check "stale state + running: no start" test "$(starts)" -eq 0
check "stale state + running: state consistent" state
check "stale state + running: notified Disabled" logged "Screen Lock Disabled"
# dead swayidle, state file absent: toggle enables (starts one)
mkstubs; run toggle-idle.sh; settle
check "dead swayidle: starts one" test "$(starts)" -eq 1
check "dead swayidle: running, no state" running
# idle.sh clears a stale state file
check "toggle-idle: never creates i3 state file" test ! -e "$T/home/.lock_disabled_state"
mkstubs; mkdir -p "$SD"; touch "$SD/idle_disabled"; run idle.sh; settle
check "idle.sh clears stale state file" test ! -f "$SD/idle_disabled"
mkstubs; touch "$T/home/.lock_disabled_state"; run idle.sh; settle
check "idle.sh leaves i3 state file alone" i3state
mkstubs; touch "$T/home/.lock_disabled_state" "$T/running"; run toggle-idle.sh; settle
check "toggle-idle disable leaves i3 state file alone" i3state
mkstubs; touch "$T/home/.lock_disabled_state"; run toggle-idle.sh; settle
check "toggle-idle enable leaves i3 state file alone" i3state

mkstubs; printf '#!/bin/bash\necho "slurp" >> "$LOG"; exit 1\n' > "$T/bin/slurp"
run screenshot.sh area; rc=$?
check "screenshot area cancelled exits 0" test $rc -eq 0
check "screenshot area cancelled: no grim" notlogged "grim"
check "screenshot area cancelled: no wl-copy" notlogged "wl-copy"
check "screenshot area cancelled: no notify" notlogged "notify-send"

mkstubs; printf '#!/bin/bash\necho "slurp" >> "$LOG"; echo "1,2 3x4"\n' > "$T/bin/slurp"
run screenshot.sh area; rc=$?
check "screenshot area ok" test $rc -eq 0
check "screenshot area: grim -g" logged "grim -g 1,2 3x4 -"
check "screenshot area: wl-copy" logged "wl-copy"
check "screenshot area: notified copied" logged "Area copied"
mkstubs; printf '#!/bin/bash\necho "slurp" >> "$LOG"; echo "1,2 3x4"\n' > "$T/bin/slurp"
printf '#!/bin/bash\necho "grim $*" >> "$LOG"; exit 1\n' > "$T/bin/grim"
run screenshot.sh area; rc=$?
check "screenshot area grim fails: non-zero" test $rc -ne 0
check "screenshot area grim fails: no copied claim" notlogged "copied"
mkstubs; printf '#!/bin/bash\necho "slurp" >> "$LOG"; echo "1,2 3x4"\n' > "$T/bin/slurp"
printf '#!/bin/bash\necho "wl-copy $*" >> "$LOG"; cat >/dev/null; exit 1\n' > "$T/bin/wl-copy"
run screenshot.sh area; rc=$?
check "screenshot area wl-copy fails: non-zero" test $rc -ne 0
check "screenshot area wl-copy fails: no copied claim" notlogged "copied"

mkstubs; run screenshot.sh full
check "screenshot full path" grep -Eq "^grim $T/home/Pictures/Screenshots/[0-9-]+_[0-9-]+\.png\$" "$T/log"
check "screenshot full dir created" test -d "$T/home/Pictures/Screenshots"
check "screenshot full: notified Saved" logged "Saved to"
mkstubs; printf '#!/bin/bash\necho "grim $*" >> "$LOG"; exit 1\n' > "$T/bin/grim"
run screenshot.sh full; rc=$?
check "screenshot full grim fails: non-zero" test $rc -ne 0
check "screenshot full grim fails: no Saved claim" notlogged "Saved to"

mkstubs; printf '#!/bin/bash\necho "pgrep $*" >> "$LOG"; exit 1\n' > "$T/bin/pgrep"
XDG_CURRENT_DESKTOP=sway DESKTOP_SESSION=sway GDMSESSION=sway run toggle-nightlight.sh; settle
check "nightlight starts gammastep" logged "gammastep -m wayland"

check "powermenu has swaymsg exit once" test "$(grep -c 'swaymsg exit' "$SRC/powermenu.sh")" -eq 1
check "powermenu has no i3-msg" test "$(grep -c 'i3-msg' "$SRC/powermenu.sh")" -eq 0

# sway-session.sh: stub sway records its env
mkstubs
printf '#!/bin/bash\necho "sway $*" >> "$LOG"\nfor v in XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP XDG_SESSION_TYPE GTK_THEME QT_QPA_PLATFORM ELECTRON_OZONE_PLATFORM_HINT; do echo "$v=${!v}" >> "$LOG"; done\n' > "$T/bin/sway"
chmod +x "$T/bin/sway"
run sway-session.sh; rc=$?
check "session exit 0" test $rc -eq 0
mkstubs
printf '#!/bin/bash\nfor v in GTK_IM_MODULE QT_IM_MODULE CLUTTER_IM_MODULE XMODIFIERS; do echo "$v=[${!v-unset}]" >> "$LOG"; done\n' > "$T/bin/sway"; chmod +x "$T/bin/sway"
GTK_IM_MODULE=ibus QT_IM_MODULE=ibus CLUTTER_IM_MODULE=ibus XMODIFIERS=@im=ibus run sway-session.sh
for v in GTK_IM_MODULE QT_IM_MODULE CLUTTER_IM_MODULE XMODIFIERS; do
    check "session: sway does not see $v" logged "$v=[unset]"
done
mkstubs
printf '#!/bin/bash\necho "sway $*" >> "$LOG"\nfor v in XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP XDG_SESSION_TYPE GTK_THEME QT_QPA_PLATFORM ELECTRON_OZONE_PLATFORM_HINT; do echo "$v=${!v}" >> "$LOG"; done\n' > "$T/bin/sway"; chmod +x "$T/bin/sway"
run sway-session.sh
check "session creates sway.log" test -f "$T/home/.local/state/sway/sway.log"
for p in "sway --unsupported-gpu" "XDG_CURRENT_DESKTOP=sway" "XDG_SESSION_TYPE=wayland" "XDG_SESSION_DESKTOP=sway" \
         "GTK_THEME=Material-Black-Mango" "QT_QPA_PLATFORM=wayland;xcb" "ELECTRON_OZONE_PLATFORM_HINT=auto"; do
    check "session: $p" logged "$p"
done
check "session: unset-environment after sway" before "sway --unsupported-gpu" "systemctl --user unset-environment DISPLAY WAYLAND_DISPLAY SWAYSOCK XDG_CURRENT_DESKTOP XDG_SESSION_TYPE XDG_SESSION_DESKTOP GTK_THEME"
check "session: dbus reset after sway" before "sway --unsupported-gpu" "dbus-update-activation-environment --systemd DISPLAY= WAYLAND_DISPLAY= SWAYSOCK= XDG_CURRENT_DESKTOP= XDG_SESSION_TYPE= GTK_THEME="
run sway-session.sh
check "session rotates log" test -f "$T/home/.local/state/sway/sway.log.old"

printf '#!/bin/bash\necho "sway $*" >> "$LOG"\nexit 3\n' > "$T/bin/sway"; : > "$T/log"
run sway-session.sh; rc=$?
check "session exit code equals sway's (3)" test $rc -eq 3
check "session: cleanup runs even when sway fails" logged "unset-environment"
printf '#!/bin/bash\necho "systemctl $*" >> "$LOG"; exit 1\n' > "$T/bin/systemctl"
run sway-session.sh; rc=$?
check "session: failing systemctl keeps sway exit code" test $rc -eq 3

check "session: dbus reset before unset-environment" before "dbus-update-activation-environment --systemd DISPLAY=" "systemctl --user unset-environment"

# SIGTERM to the wrapper is forwarded to sway; cleanup still runs
mkstubs
cat > "$T/bin/sway" <<'EOS'
#!/bin/bash
echo "sway started" >> "$LOG"
/bin/sleep 30 & sp=$!
trap 'echo "sway got TERM" >> "$LOG"; kill $sp 2>/dev/null; exit 143' TERM
wait
EOS
chmod +x "$T/bin/sway"
run sway-session.sh & wpid=$!
for _ in $(seq 50); do logged "sway started" && break; command sleep 0.1; done
kill -TERM $wpid
for _ in $(seq 50); do kill -0 $wpid 2>/dev/null || break; command sleep 0.1; done
if kill -0 $wpid 2>/dev/null; then wrapper_alive=1; kill -KILL $wpid 2>/dev/null; else wrapper_alive=0; fi
wait $wpid 2>/dev/null; rc=$?
check "signal: wrapper exited" test $wrapper_alive -eq 0
check "signal: sway got TERM" logged "sway got TERM"
check "signal: dbus reset after sway TERM" before "sway got TERM" "dbus-update-activation-environment --systemd DISPLAY="
check "signal: unset after dbus reset" before "dbus-update-activation-environment --systemd DISPLAY=" "systemctl --user unset-environment"
check "signal: exit status 143" test $rc -eq 143

# async job must not leave INT/QUIT ignored for sway and its children
mkstubs
printf '#!/bin/bash\nexec grep SigIgn /proc/self/status >> "$LOG"\n' > "$T/bin/sway"; chmod +x "$T/bin/sway"
run sway-session.sh
mask=$(awk '/^SigIgn:/{print $2}' "$T/log")
check "sway: SigIgn recorded" test -n "$mask"
check "sway: SIGINT/SIGQUIT not ignored" test $(( 0x${mask:-6} & 0x6 )) -eq 0

check "sway.desktop validates" desktop-file-validate "$SRC/sway.desktop"
check "sway.desktop name" grep -q '^Name=Sway (NVIDIA)$' "$SRC/sway.desktop"
check "sway.desktop exec" grep -q '^Exec=/usr/local/bin/sway-session$' "$SRC/sway.desktop"
PC="$SRC/../../config/xdg-desktop-portal/sway-portals.conf"
check "portals default=gtk" grep -qx 'default=gtk' "$PC"
check "portals Screenshot=wlr" grep -qx 'org.freedesktop.impl.portal.Screenshot=wlr' "$PC"
check "portals ScreenCast=wlr" grep -qx 'org.freedesktop.impl.portal.ScreenCast=wlr' "$PC"
check "sway config includes /etc/sway/config.d/*" grep -qx 'include /etc/sway/config.d/\*' "$SRC/../../config/sway/config"

# c() clipboard helper
ZF="$SRC/../../config/zsh/.zshrc_functions"
mkstubs; printf '#!/bin/bash\necho "wl-copy $*" >> "$LOG"; cat >/dev/null\n' > "$T/bin/wl-copy"
printf '#!/bin/bash\necho "xclip $*" >> "$LOG"; cat >/dev/null\n' > "$T/bin/xclip"; chmod +x "$T/bin/"*
PATH="$T/bin:$PATH" WAYLAND_DISPLAY=x DISPLAY=:0 LOG="$T/log" zsh -c "source '$ZF'; echo hi | c"
check "c() uses wl-copy on wayland" logged "wl-copy"
check "c() wayland: no xclip" notlogged "xclip"
: > "$T/log"
env -u WAYLAND_DISPLAY PATH="$T/bin:$PATH" DISPLAY=:0 LOG="$T/log" zsh -c "source '$ZF'; echo hi | c"
check "c() uses xclip on X11" logged "xclip -selection clipboard"

# main.sh menu
out=$(printf '9\n' | bash "$SRC/../../main.sh" 2>&1); rc=$?
check "main.sh invalid exits non-zero" test $rc -ne 0
check "main.sh invalid message" grep -q 'Invalid option' <<<"$out"
check "main.sh menu: 4 is Exit" grep -qF 'echo "4) Exit"' "$SRC/../../main.sh"
check "main.sh menu: 5 is Sway setup" grep -qF 'echo "5) Sway setup"' "$SRC/../../main.sh"
check "main.sh menu: prompt 1-5" grep -qF 'choice [1-5]' "$SRC/../../main.sh"
check "main.sh has Sway setup once" test "$(grep -c 'Sway setup' "$SRC/../../main.sh")" -eq 1

SF=$(sed -n '/^function sway_setup()/,/^}/p' "$SRC/../../main.sh")
check "sway_setup extracted" test -n "$SF"
check "sway_setup stows config as user" grep -qF '(cd "$DOTFILES_DIR/config" && stow .)' <<<"$SF"
check "sway_setup does not call run_stow" test "$(grep -c 'run_stow' <<<"$SF")" -eq 0
check "sway_setup has no sudo stow" test "$(grep -E '_sudo.*stow|sudo.*stow' <<<"$SF" | wc -l)" -eq 0

# Window rules + exec comma safety
SC="$SRC/../../config/sway"
while IFS='|' read -r ws m; do # matcher must be on an assign line with the expected workspace
    check "rules.conf assigns $m to $ws" grep -qx -e "$ws" <(grep '^assign ' "$SC/rules.conf" | grep -F -e "$m" | awk '{print $NF}')
done <<'RULES'
$ws1|app_id="^brave-browser$"
$ws2|app_id="^(code|com\.microsoft\.VSCode)$"
$ws3|app_id="^slack$"
$ws3|app_id="^discord$"
$ws8|class="^steam$"
$ws8|app_id="^org\.vinegarhq\.Sober$"
$ws9|app_id="^mpv$"
$ws9|app_id="^com\.stremio\.stremio$"
$ws10|app_id="^brave-pjibgclleladliembfgfagdaldikeohf-Default$"
$ws10|class="Brave-browser" title="^Spotify(?!.* - Brave$)"
RULES
check "no generic brave-.*-Default rule" test "$(grep -c 'brave-\.\*-Default' "$SC/rules.conf")" -eq 0
check "default_border pixel 1" grep -qx 'default_border pixel 1' "$SC/config"
check "default_floating_border pixel 1" grep -qx 'default_floating_border pixel 1' "$SC/config"
check "no ghostty border rule left" test "$(grep -c 'ghostty.*border' "$SC/rules.conf")" -eq 0
check "fullscreen inhibits idle" grep -qx 'for_window \[all\] inhibit_idle fullscreen' "$SC/config"
check "polkit agent not exec_always" test "$(grep -c '^exec_always.*polkit' "$SC/config")" -eq 0
check "polkit agent started via exec" grep -q '^exec /usr/lib/policykit-1-gnome/polkit-gnome-authentication-agent-1' "$SC/config"
check "waybar language format is uppercase span" jq -e '."sway/language".format == "<span text_transform=\"uppercase\">{short}</span>"' "$SC/../waybar/config.jsonc"
check "waybar position is bottom" jq -e '.position == "bottom"' "$SC/../waybar/config.jsonc"
check "spotify regex matches web-app title" grep -qP '^Spotify(?!.* - Brave$)' <<<"Spotify - Web Player: Listen to Music, Podcasts, and Audiobooks Online"
check "spotify regex rejects main-window title" bash -c '! grep -qP "^Spotify(?!.* - Brave\$)" <<<"Spotify - Web Player: Listen to Music - Brave"'
check "rules.conf has no jellyfin/ppsspp" test "$(grep -ciE 'jellyfin|ppsspp' "$SC/rules.conf")" -eq 0
check "no unquoted comma in exec lines" test "$(grep -E '^[[:space:]]*(bindsym[^#]* )?exec(_always)?[[:space:]]+[^"'"'"'[:space:]][^#]*,' "$SC/config" | wc -l)" -eq 0

check "waybar volume text is white" awk '/^#pulseaudio \{/{f=1} f&&/color: #ffffff;/{ok=1} f&&/\}/{f=0} END{exit !ok}' config/waybar/style.css
echo "passed=$pass failed=$fail"
[ "$fail" -eq 0 ]

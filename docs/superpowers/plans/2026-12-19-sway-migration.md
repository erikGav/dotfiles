# i3 → sway Migration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A sway (Wayland) session that fully replaces the i3 (X11) session, installed from the dotfiles repo, with i3 left untouched as a fallback.

**Architecture:** New files only, under `config/sway`, `config/waybar`, `config/xdg-desktop-portal`, `scripts/sway` and `packages/sway`, stowed to `~/.config` by the existing `run_stow`. GDM starts sway through a wrapper (`scripts/sway/sway-session.sh`) that sets session-only env vars and runs `sway --unsupported-gpu`. Window rules are written only after nested-sway testing reveals the real `app_id`s.

**Tech Stack:** sway 1.11, waybar 0.15, swaylock 1.8.4, swayidle 1.9, swaybg, wl-clipboard, grim, slurp, rofi 2.0 (Wayland backend), dunst, gammastep, xdg-desktop-portal-wlr. All from Ubuntu 26.04's archive. Bash for scripts.

**Spec:** `docs/superpowers/specs/2026-12-19-sway-migration-design.md`

## Global Constraints

- Ubuntu archive packages only. No PPAs, no source builds.
- **Never modify i3 files:** `config/i3/*`, `config/i3blocks/*`, `scripts/i3/*`, `scripts/i3blocks/*`, `scripts/rofi/*`, `config/rofi/*`, `config/gammastep/config.ini`, `home/.xprofile`. Shared files may only get additive changes that keep working under i3: `config/zsh/.zshrc_functions`, `main.sh`, `~/.config/brave-flags.conf`.
- No env changes outside the wrapper: no `/etc/environment`, no `~/.config/environment.d`.
- Sway must be launched with `--unsupported-gpu` (NVIDIA 580.196.07). `libnvidia-extra-580` must stay installed.
- Monitor: `DP-1` (Wayland name), `3440x1440@144Hz`.
- Keyboard: `xkb_layout us,il,ru`, `xkb_options grp:win_space_toggle`. `$mod+space` is **not** bound in sway. A comment suggests `$mod+Shift+f` / `$mod+grave` for "focus mode_toggle".
- Palette (copied from i3):
  - window colors:
    - `client.focused #ebb677 #1b1c27 #af8360`
    - `focused_inactive #cea275 #1b1c27 #6d5746`
    - `unfocused #52453c #1b1c27 #8f694f`
    - `urgent #783d38 #1b1c27 #ebb677`
    - `placeholder #6d5746 #1b1c27 #af8360`
  - bar: bg `#1b1c27`, text `#ebb677`, separator `#af8360`
  - workspaces:
    - focused `#783d38/#783d38/#ebb677`
    - active `#cea275/#6d5746/#1b1c27`
    - inactive `#52453c/#1b1c27/#cea275`
    - urgent `#783d38/#ebb677/#1b1c27`
  - language indicator `#00BFFF`; network `#00FF00`
- Fonts: windows `pango:MesloLGS NF 10`; bar `DejaVu Sans Condensed`, `Font Awesome 7 Free`, `Font Awesome 7 Brands`, 12 pt.
- Workspace names are exactly as in `config/i3/config`: `"1: "`, `"2: "`, `"3: "`, `"4"` … `"7"`, `"8: "`, `"9: "`, `"10: "`.
- Wallpaper `~/dotfiles/scripts/misc/wallpaper.jpeg`; lock image `~/dotfiles/scripts/misc/locked.png`.
- Idle: lock at 600 s, outputs off at 900 s.
- Commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Work on branch `sway`.
- Any command needing sudo is handed to the user to run as `! <command>`. The builder can't enter a password.

## Review Focus

1. **A nested or test sway also runs the autostart list.** It would launch a second Brave, Slack and swayidle inside the test window. Expected: when `SWAY_NESTED=1`, `autostart.sh` and `idle.sh` start nothing. (Test in Task 3.)
2. **Idle toggle pressed twice quickly, or with swayidle already dead.** Expected: the state file and the running swayidle always agree, with no duplicate swayidle. (Test in Task 3.)
3. **Screenshot area selection cancelled with Esc** (slurp exits non-zero). Expected: no empty file, no clipboard overwrite, no error notification. (Test in Task 3.)
4. **`c` clipboard helper under i3 after the change.** Expected: it still uses `xclip` when `WAYLAND_DISPLAY` is unset. (Test in Task 5.)
5. **`main.sh` menu after the new entry.** Expected: options 1–3 behave exactly as before, and invalid input still exits non-zero. (Test in Task 5.)

---

### Task 1: Package list and install

**Files:**
- Create: `packages/sway`

**Interfaces:**
- Produces: `packages/sway`, one package per line, consumed by `install_packages` in `main.sh` (Task 5).

- [ ] **Step 1: Write `packages/sway`** with:
  - `sway`, `swaybg`, `swayidle`, `swaylock`
  - `waybar`, `wl-clipboard`, `grim`, `slurp`
  - `xdg-desktop-portal-wlr`, `xdg-desktop-portal-gtk`
  - `rofi`, `dunst`, `gammastep`, `libnotify-bin`
  - `network-manager-gnome`, `blueman`, `policykit-1-gnome`
  - `fonts-font-awesome`, `xwayland`

- [ ] **Step 2: Check every name exists in 26.04**

  Run: `xargs -a packages/sway apt-cache policy | grep -B1 'Candidate: (none)'`
  Expected: no output. Fix any name that shows up.

- [ ] **Step 3: User installs**

  Hand over: `! sudo apt install -y $(cat ~/dotfiles/packages/sway)`
  Verify: `sway --version` prints `sway version 1.11`, and `dpkg -l libnvidia-extra-580 | grep ^ii` still matches.

- [ ] **Step 4: Commit** `packages/sway` (`feat(sway): add package list`).

### Task 2: Core sway config

**Files:**
- Create: `config/sway/config`

**Interfaces:**
- Consumes: the scripts from Task 3 by path: `~/dotfiles/scripts/sway/{autostart.sh,idle.sh,toggle-idle.sh,powermenu.sh,toggle-nightlight.sh,screenshot.sh}`.
- Produces: `config/sway/config`, ending with the line `include ~/.config/sway/rules.conf` (created in Task 6), followed by `include /etc/sway/config.d/*`.

- [ ] **Step 1: Write the config.** Port `config/i3/config` line by line, keeping every binding, mode and color. Change only these:
  - **Display and input:**
    - `output DP-1 mode 3440x1440@144Hz` and `output * bg ~/dotfiles/scripts/misc/wallpaper.jpeg fill`
    - `input type:keyboard { xkb_layout us,il,ru; xkb_options grp:win_space_toggle }`
    - No `$mod+space` binding; add the suggestion comment from Global Constraints above the input block.
  - **Basics:**
    - `set $term ghostty`; `$mod+Return exec $term`
    - `$mod+Shift+r reload`
    - `tiling_drag enable`
  - **Lock and screenshots:**
    - `$mod+l exec swaylock -f -i ~/dotfiles/scripts/misc/locked.png`
    - `$mod+Shift+l exec ~/dotfiles/scripts/sway/toggle-idle.sh`
    - `Print exec ~/dotfiles/scripts/sway/screenshot.sh area`
    - `Shift+Print exec ~/dotfiles/scripts/sway/screenshot.sh full`
  - **Script paths:**
    - `$mod+End`: `scripts/sway/toggle-nightlight.sh`
    - `$mod+Shift+e`: rofi `-modi "power-menu:~/dotfiles/scripts/sway/powermenu.sh …"`, with the same args and theme as i3
  - **Volume keys:** the same `pactl` commands, with the `$refresh_i3blocks` part removed.
  - **Bar:** `bar { swaybar_command waybar }`.
  - **Startup:**
    - `exec ~/dotfiles/scripts/sway/autostart.sh`
    - `exec ~/dotfiles/scripts/sway/idle.sh`
    - `exec_always /usr/lib/policykit-1-gnome/polkit-gnome-authentication-agent-1`
    - `exec gnome-keyring-daemon --start --components=pkcs11,secrets,ssh`
  - **Removed:** `xrandr`, `setxkbmap`, `feh`, `xss-lock`, `dex`, `ibus-daemon`, `nm-applet`, the `exec brave-browser` / gammastep / slack lines (they move to `autostart.sh`), all `assign`/`for_window` lines (they move to Task 6), and `restart`.
  - **Kept:** `for_window [class="Yad"] floating enable`, also matching `[app_id="yad"]`.

- [ ] **Step 2: Create an empty placeholder** at `config/sway/rules.conf` so includes resolve (Task 6 fills it).

- [ ] **Step 3: Validate**

  Run: `sway --validate --unsupported-gpu -c config/sway/config`
  Expected: exit 0, no `Error` lines.

- [ ] **Step 4: Prove i3 is untouched**

  Run: `git diff --stat main -- config/i3 config/i3blocks scripts/i3 scripts/i3blocks scripts/rofi config/rofi config/gammastep home`
  Expected: empty.

- [ ] **Step 5: Commit** (`feat(sway): core config ported from i3`).

### Task 3: Sway scripts

**Files:**
- Create: `scripts/sway/autostart.sh`, `scripts/sway/idle.sh`, `scripts/sway/toggle-idle.sh`, `scripts/sway/screenshot.sh`, `scripts/sway/toggle-nightlight.sh`, `scripts/sway/powermenu.sh`
- Test: `scripts/sway/tests/run.sh`

**Interfaces:**
- Produces:
  - `autostart.sh` (no args)
  - `idle.sh` (no args; `exec swayidle -w …`)
  - `toggle-idle.sh` (no args)
  - `screenshot.sh area|full`
  - `toggle-nightlight.sh` (no args)
  - `powermenu.sh` (same CLI as `scripts/rofi/powermenu.sh`)
- Contract: when `SWAY_NESTED=1`, `autostart.sh` and `idle.sh` exit 0 immediately and start nothing.

- [ ] **Step 1: Write `scripts/sway/tests/run.sh`.** It puts stub `swayidle`, `grim`, `slurp`, `wl-copy`, `notify-send`, `gammastep`, `pgrep`, `pkill` and the autostart binaries on a temp `PATH`, so each stub just appends its name and args to `$LOG`. It uses a temp `$HOME`. Assertions:
  - `SWAY_NESTED=1 autostart.sh` → `$LOG` is empty.
  - `SWAY_NESTED=1 idle.sh` → `$LOG` is empty.
  - `autostart.sh` → `$LOG` contains:
    - `nm-applet --indicator`, `blueman-applet`, `update-notifier`, `/usr/libexec/deja-dup/deja-dup-monitor`, `remmina -i`, `xdg-user-dirs-gtk-update`
    - `gammastep -m wayland`, `brave-browser`, `slack-work-hours.sh`
    - `pactl set-sink-volume @DEFAULT_SINK@ 100%`
  - With the `remmina` stub removed from `PATH`, `autostart.sh` still exits 0 and logs the rest.
  - `idle.sh` → `$LOG` has `swayidle -w timeout 600`, `timeout 900`, `before-sleep`, `lock`.
  - `toggle-idle.sh` once:
    - starting state: no state file, swayidle running
    - after: `$HOME/.lock_disabled_state` exists and `pkill -x swayidle` was logged
  - `toggle-idle.sh` twice: the state file is gone and `idle.sh` was started once.
  - `screenshot.sh area` with `slurp` exiting 1 → no `grim` or `wl-copy` call, exit 0.
  - `screenshot.sh full` → `grim` called with a path matching `$HOME/Pictures/Screenshots/[0-9-]+_[0-9-]+\.png`.
  - `toggle-nightlight.sh` with `pgrep` stub "not running" → logs `gammastep -m wayland`.
  - `grep -c 'swaymsg exit' powermenu.sh` → 1; `grep -c 'i3-msg' powermenu.sh` → 0.

- [ ] **Step 2: Run the tests, expect failures**

  Run: `bash scripts/sway/tests/run.sh`
  Expected: FAIL (scripts missing).

- [ ] **Step 3: Implement the scripts:**
  - `autostart.sh`: loops over the command list above; starts each with `setsid -f` only if `command -v` finds its first word. The volume command keeps the `sleep 3` from i3.
  - `idle.sh`: `exec swayidle -w` with:
    - `timeout 600 'swaylock -f -i …locked.png'`
    - `timeout 900 'swaymsg "output * power off"' resume 'swaymsg "output * power on"'`
    - `before-sleep '…swaylock…'` and `lock '…swaylock…'`
  - `toggle-idle.sh`: uses the same state file and notification text as `scripts/i3/toggle-i3lock.sh`. Disable = `pkill -x swayidle` + touch the state file. Enable = `setsid -f idle.sh` + remove the state file.
  - `screenshot.sh`:
    - `area`: `geom=$(slurp) || exit 0`, then `grim -g "$geom" - | wl-copy`
    - `full`: `mkdir -p` the folder, then `grim` to a timestamped file
    - both send a `notify-send -t 1300` on success
  - `toggle-nightlight.sh`: a copy of `scripts/i3/toggle-nightlight.sh` with session label `sway` and start command `gammastep -m wayland`.
  - `powermenu.sh`: a copy of `scripts/rofi/powermenu.sh` with `actions[logout]="swaymsg exit"`.
  - All scripts start with `#!/bin/bash` and are `chmod +x`.

- [ ] **Step 4: Run the tests and syntax checks**

  Run: `bash scripts/sway/tests/run.sh && for f in scripts/sway/*.sh; do bash -n "$f"; done`
  Expected: all PASS, no syntax errors.

- [ ] **Step 5: Commit** (`feat(sway): session scripts with tests`).

### Task 4: Waybar

**Files:**
- Create: `config/waybar/config.jsonc`, `config/waybar/style.css`

**Interfaces:**
- Consumes: `bar { swaybar_command waybar }` from Task 2.

- [ ] **Step 1: Write `config.jsonc`** as plain JSON (no comments), so `jq` can check it:
  - **Placement:** `layer: top`, `position: top`.
  - **Left:** `sway/workspaces` (`disable-scroll: false`, `all-outputs: true`, `format: "{name}"`), `sway/mode`.
  - **Right**, in order:
    - `network`: Wi-Fi `{essid}`, ethernet `{ifname} {ipaddr}`; `on-click-right`: `sh -c "ip -4 -o addr show | awk '!/ lo /{print \$4}' | cut -d/ -f1 | head -1 | wl-copy"`
    - `cpu`: `interval: 5`
    - `memory`: `interval: 5`, absolute GiB (i3blocks used `PERCENT=false`)
    - `pulseaudio`:
      - `on-click`: `pactl set-sink-mute @DEFAULT_SINK@ toggle`
      - scroll step 10
    - `clock`:
      - `format: "{:%a %d/%m/%Y %H:%M}"`
      - `tooltip-format: "<tt>{calendar}</tt>"`
    - `sway/language`: `format: "{short}"`
    - `tray`: `spacing: 6`

- [ ] **Step 2: Write `style.css`** with the Global Constraints palette and fonts. Network text `#00FF00`, language `#00BFFF`, separators via `border-left: 1px solid #af8360` between right modules.

- [ ] **Step 3: Validate**

  Run: `jq empty config/waybar/config.jsonc && grep -c '#1b1c27' config/waybar/style.css`
  Expected: `jq` exits 0, count ≥ 1. (A visual check happens in Task 6.)

- [ ] **Step 4: Commit** (`feat(sway): waybar config and style`).

### Task 5: Session entry, portals, shared-file edits, main.sh

**Files:**
- Create:
  - `scripts/sway/sway-session.sh`
  - `scripts/sway/sway.desktop`
  - `config/xdg-desktop-portal/sway-portals.conf`
- Modify: `config/zsh/.zshrc_functions` (the `c()` function, lines 1–12), `main.sh` (add `sway_setup`, extend `print_menu`)
- Test: `scripts/sway/tests/run.sh` (extend)

**Interfaces:**
- Produces:
  - `/usr/local/bin/sway-session`, a symlink to `~/dotfiles/scripts/sway/sway-session.sh`
  - `/usr/local/share/wayland-sessions/sway.desktop`, which shadows Ubuntu's file of the same name (`/usr/local/share` comes before `/usr/share` in `XDG_DATA_DIRS`), so GDM lists only "Sway (NVIDIA)"
  - `main.sh` function `sway_setup()`

- [ ] **Step 1: Extend `tests/run.sh`:**
  - **`sway-session.sh`** with `sway` stubbed:
    - the log shows `sway --unsupported-gpu`
    - the stub sees `XDG_CURRENT_DESKTOP=sway`, `XDG_SESSION_TYPE=wayland`, `GTK_THEME=Material-Black-Mango`, `QT_QPA_PLATFORM=wayland;xcb`, `ELECTRON_OZONE_PLATFORM_HINT=auto`
  - **`desktop-file-validate scripts/sway/sway.desktop`** exits 0, and `grep '^Name=Sway (NVIDIA)$'` matches.
  - **`c()` helper**, run with `zsh -c 'source config/zsh/.zshrc_functions; echo hi | c'`:
    - `WAYLAND_DISPLAY=x` with `wl-copy` stubbed → `wl-copy` is called
    - `WAYLAND_DISPLAY` unset, `DISPLAY=:0`, `xclip` stubbed → `xclip -selection clipboard` is called
  - **`main.sh` menu:** `printf '9\n' | bash main.sh` exits non-zero with "Invalid option"; `grep -c 'Sway setup' main.sh` → 1.

- [ ] **Step 2: Run the tests, expect failures:** `bash scripts/sway/tests/run.sh` → FAIL on the new cases.

- [ ] **Step 3: Implement:**
  - **`sway-session.sh`:**
    - exports the five variables above
    - rotates `~/.local/state/sway/sway.log` to `sway.log.old`
    - runs `exec sway --unsupported-gpu "$@" >~/.local/state/sway/sway.log 2>&1`
  - **`sway.desktop`:**
    - `Type=Application`, `Name=Sway (NVIDIA)`, `Comment=Sway on NVIDIA (dotfiles)`
    - `Exec=/usr/local/bin/sway-session`, `DesktopNames=sway`
  - **`sway-portals.conf`:**
    ```
    [preferred]
    default=gtk
    org.freedesktop.impl.portal.Screenshot=wlr
    org.freedesktop.impl.portal.ScreenCast=wlr
    ```
  - **`c()` in `.zshrc_functions`:** add a branch before the `DISPLAY` branch: `[[ -n "$WAYLAND_DISPLAY" ]] && command -v wl-copy` → `wl-copy`.
  - **`main.sh`:**
    - add `sway_setup()`:
      1. `install_packages "$DOTFILES_DIR/packages/sway"`
      2. `_sudo ln -sfn "$DOTFILES_DIR/scripts/sway/sway-session.sh" /usr/local/bin/sway-session`
      3. `_sudo install -Dm644 "$DOTFILES_DIR/scripts/sway/sway.desktop" /usr/local/share/wayland-sessions/sway.desktop`
      4. `mkdir -p ~/Pictures/Screenshots ~/.local/state/sway`
      5. `run_stow`
    - menu: add `4) Sway setup` and move Exit to `5`; the prompt becomes `[1-5]`. Options 1–3 are unchanged.

- [ ] **Step 4: Run the tests:** `bash scripts/sway/tests/run.sh` → all PASS. `bash -n main.sh` → exit 0.

- [ ] **Step 5: User runs setup.**
  - Hand over: `! cd ~/dotfiles && bash main.sh` and choose `4`.
  - Then ask the user to add `--ozone-platform-hint=auto` as a new line in `~/.config/brave-flags.conf`. That file isn't in dotfiles; leave that decision to the user.
  - Verify:
    - `readlink -f ~/.config/sway` → `~/dotfiles/config/sway`
    - `ls -l ~/.config/xdg-desktop-portal/sway-portals.conf` → a symlink into dotfiles
    - `ls /usr/local/share/wayland-sessions/sway.desktop` exists

- [ ] **Step 6: Commit** (`feat(sway): session entry, portals, setup menu`).

### Task 6: Phase A, nested sway and window rules

**Files:**
- Modify: `config/sway/rules.conf`
- Modify: `docs/superpowers/specs/2026-12-19-sway-migration-design.md` (add a "Measured IDs" table)

- [ ] **Step 1: Start nested sway from i3:** `SWAY_NESTED=1 sway --unsupported-gpu &`
  - Expected: a sway window with waybar and the wallpaper.
  - If it fails to render, record the error from stderr in the spec, skip to Task 7, and do Step 2 there instead.

- [ ] **Step 2: Collect the IDs.** For each app in the spec's window-rules table, launch it with `WAYLAND_DISPLAY=wayland-1` (check the socket name in `$XDG_RUNTIME_DIR`), then run `swaymsg -t get_tree | jq -r '.. | select(.pid? and .type=="con") | "\(.app_id) \(.window_properties.class // "-") \(.name)"'`.
  - Single-instance apps would just open in the running i3 copy, so use a separate instance:
    - Brave and VS Code: launch with `--user-data-dir=$(mktemp -d)`
    - Slack and Discord: ask the user to quit the i3 copy first
    - Steam: skip (always X11; use `class="steam"`)
  - Record each result in the spec's "Measured IDs" table.

- [ ] **Step 3: Write `rules.conf`.** One `assign` per app, plus a `for_window` (focus, or `focus, fullscreen enable`) mirroring the i3 config. Use the measured `app_id`, and add the `class` matcher too where an app was seen both ways. For the Spotify web app, match its measured `app_id` (or `title="Spotify"` if the app_id is generic), and make sure the main Brave rule doesn't catch it. Order the Spotify rule before the general Brave rule.

- [ ] **Step 4: Validate and reload:** `sway --validate --unsupported-gpu -c config/sway/config` → exit 0. Then `swaymsg -s $XDG_RUNTIME_DIR/sway-ipc.$UID.<nested-sway-pid>.sock reload` and relaunch two apps; each lands on its workspace.

- [ ] **Step 5: Check rofi in nested sway:** run `WAYLAND_DISPLAY=wayland-1 rofi -show drun` and `rofi -show window`. Both should open inside the nested window. Record any failure as a known issue for Task 7.

- [ ] **Step 6: Commit** (`feat(sway): window rules from measured app_ids`).

### Task 7: Phase B, real login with the user's checklist

**Files:**
- Create: `docs/superpowers/plans/2026-12-19-sway-phase-b-checklist.md`
- Modify: the spec (add a "Known issues" section)

- [ ] **Step 1: Write the checklist.** One checkbox per item in the spec's phase B list, each with the exact action and the pass condition. Example: "Press `$mod+3` → workspace `3: ` focused, waybar highlights it `#783d38`." Include how to get back to i3 (`$mod+Shift+e` → logout → pick i3 at the gear menu), and how to send logs: `~/.local/state/sway/sway.log`, `journalctl --user -b`.

- [ ] **Step 2: User logs into "Sway (NVIDIA)" and runs the checklist.** The builder waits for the report.

- [ ] **Step 3: Fix each failure** in the owning file. Re-run that task's tests, commit, and ask the user to recheck only the failed items. A failure that can't be fixed with archive packages goes into the spec's "Known issues" section (symptom, cause, workaround). Already listed there: the resume black screen (also happens on X11), and single-window sharing limits.

- [ ] **Step 4: Commit** (`docs(sway): phase B results and known issues`).

### Task 8: Phase C, daily use and merge decision

- [ ] **Step 1:** The user uses sway as the main session for about a week. Fix issues the same way as in Task 7, Step 3.
- [ ] **Step 2:** The user decides whether any known issue is a dealbreaker, and whether to merge `sway` into `main`. Don't merge without that decision. i3 files stay in the repo either way.

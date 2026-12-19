# i3 (X11) → sway (Wayland) migration — design

Date: 2026-12-19 · Branch: `sway` · Status: draft v2 (after builder check), awaiting approval

## Why

X11 is being phased out: GNOME 50 dropped its X11 session, and fewer things will support X11 over time. The user wants to move to Wayland now, while i3 still works, rather than be forced later. Sway was chosen because it reads almost the same config language as i3 and installs from Ubuntu's archive with no extra work.

The migration has many moving parts. Every part must be tested and confirmed before sway becomes the daily session.

## Current state (verified 2026-12-19)

- **Ubuntu 26.04.1 LTS** (upgraded from 24.04 today), kernel 7.0.0-48, GDM 50.3.
- **GPU:** RTX 4060 Ti, NVIDIA 580.196.07 (`nvidia-driver-580`, `nvidia_drm modeset=1`). `libnvidia-extra-580` provides `gbm/nvidia-drm_gbm.so`, which every Wayland compositor needs here. Losing it broke GDM once during the upgrade, so it must stay installed.
- **Monitor:** one HP 34" ultrawide, 3440x1440 @ 144 Hz. X11 calls it `DP-0`; Wayland/DRM calls it **`DP-1`** (seen in the GDM log).
- **i3 setup** (in `~/dotfiles`, stowed to `~/.config`): `config/i3/config`, `config/i3blocks/config`, `scripts/i3/*`, `scripts/i3blocks/*`, `scripts/rofi/*`, `config/rofi/*`, `config/gammastep/config.ini`, `home/.xprofile`.
- **Apps:** Brave (main browser, plus a Spotify web app), VS Code, Slack, Discord, Ghostty, Thunar, mpv, Steam, Sober (flatpak), PPSSPP, Stremio 4.4.168 (flatpak, pinned), Jellyfin desktop.
- **Available from apt on 26.04:** sway 1.11 (includes the NVIDIA explicit-sync fix), waybar 0.15, swaylock 1.8.4, swayidle 1.9, swaybg, wl-clipboard, grim, slurp, kanshi, xdg-desktop-portal-wlr 0.8. **rofi 2.0.0 has a working Wayland backend** (`rofi -h` lists "wayland enabled"). dunst 1.12 is installed and supports Wayland.

## Goals

1. Sway becomes a full daily-driver replacement for i3: same workspaces, keybindings, colors, apps and automation.
2. Every X11-only piece is replaced with the native Wayland tool, not kept running in an X11 compatibility mode.
3. Everything installs reproducibly through `main.sh` and the dotfiles repo, like the i3 setup does.
4. Each part is tested and passes before sway becomes the default session.

## Non-goals

- Removing i3. It stays installed and selectable at login indefinitely, as a fallback.
- Changing the workflow. Same keybindings, workspace layout and icons. The only exceptions are listed under "Behavior changes".
- Bringing back AAC Bluetooth audio. The user accepted SBC for the Galaxy Buds2.
- Running flameshot on Wayland. It stays for i3; sway gets grim + slurp.

## Anti-goals (a failure even if sway works)

- **Anything that breaks the i3 session.** i3 files are not overwritten. Shared files are changed only in ways that keep working under i3, and only where listed below.
- Source builds, PPAs or third-party repos for the sway stack. Ubuntu's archive only.
- System-wide environment changes, such as `/etc/environment` or `~/.config/environment.d`, that would also apply to the i3 session.

## Approaches considered

1. **Straight copy of i3:** run i3blocks inside swaybar, keep X-era tools running through XWayland. Fewest changes, but it keeps X11 dependencies that will rot. **Rejected by the user:** "adjusting to fit might cause issues down the road."
2. **Update to fit sway (chosen):** replace every X11 tool with its Wayland equivalent (waybar, swaylock/swayidle, swaybg, wl-clipboard, grim/slurp), keeping the look and keybindings.
3. **Sway version:** 24.04's sway 1.9 lacked explicit sync, so it flickered on NVIDIA; building from source was considered. **Resolved by upgrading to 26.04 first**, which ships sway 1.11 and rofi 2.0 with Wayland support. Done 2026-12-19.

## Design

### Repo layout (new files only, on branch `sway`)

```
config/sway/config                  # main sway config (stowed to ~/.config/sway)
config/waybar/config.jsonc          # bar layout
config/waybar/style.css             # bar colors (same palette as i3bar)
config/xdg-desktop-portal/sway-portals.conf
scripts/sway/sway-session.sh        # session wrapper: env vars + exec sway --unsupported-gpu
scripts/sway/sway.desktop           # GDM session entry, installed to /usr/local/share/wayland-sessions/
scripts/sway/powermenu.sh           # copy of scripts/rofi/powermenu.sh, logout → swaymsg exit
scripts/sway/toggle-nightlight.sh   # copy, starts gammastep -m wayland
scripts/sway/toggle-idle.sh         # replaces toggle-i3lock.sh (xset → swayidle on/off)
scripts/sway/screenshot.sh          # grim/slurp wrapper
packages/sway                       # apt package list for sway
```

`config/` is stowed to `~/.config` by the existing `run_stow`, so the new folders link automatically.

**Shared files changed (additive, still work under i3):**
- `config/zsh/.zshrc_functions`: the clipboard helper uses `wl-copy` when `$WAYLAND_DISPLAY` is set, and `xclip` otherwise.
- `main.sh`: a new menu entry, "Sway setup". It installs `packages/sway`, the session wrapper and `.desktop` file (with sudo), then runs stow. The existing options are unchanged.
- `~/.config/brave-flags.conf` (not in dotfiles today; the builder may add it to `config/`): add `--ozone-platform-hint=auto`. Brave then picks X11 under i3 and Wayland under sway on its own.

### Session start

- Ubuntu's sway package ships `/usr/share/wayland-sessions/sway.desktop`, which won't start on NVIDIA without the flag. The setup step hides it, with a `NoDisplay`/`Hidden` override in `/usr/local/share/wayland-sessions/` (builder's call on how), so GDM shows only the working entry.
- GDM shows a new **"Sway (NVIDIA)"** entry from `/usr/local/share/wayland-sessions/sway.desktop`. Its `Exec` points to `sway-session.sh`, installed to `/usr/local/bin/sway-session`.
- The wrapper sets the session-only environment, then runs `exec sway --unsupported-gpu`. NVIDIA isn't officially supported by sway, and it refuses to start without that flag.
  - `XDG_CURRENT_DESKTOP=sway`, `XDG_SESSION_DESKTOP=sway`, `XDG_SESSION_TYPE=wayland`
  - `GTK_THEME=Material-Black-Mango` (replaces `.xprofile`, which Wayland sessions don't read)
  - `QT_QPA_PLATFORM="wayland;xcb"`, `ELECTRON_OZONE_PLATFORM_HINT=auto`
  - The builder may add NVIDIA variables (`GBM_BACKEND`, `__GLX_VENDOR_LIBRARY_NAME`, `WLR_RENDERER=vulkan`) **only if testing shows a need**, recording why in a comment.
- The sway config ends with `include /etc/sway/config.d/*`. Ubuntu's file there pushes the session environment to systemd/D-Bus, which portals and gnome-keyring need.

### Replacement map

| i3 / X11 piece | sway replacement |
|---|---|
| `xrandr --output DP-0 --mode 3440x1440 --rate 144` | `output DP-1 mode 3440x1440@144Hz` (the builder confirms the name with `swaymsg -t get_outputs`; matching by make/model string is fine too) |
| `setxkbmap -layout us,il,ru -option grp:win_space_toggle` | `input type:keyboard { xkb_layout us,il,ru; xkb_options grp:win_space_toggle }` |
| kbdd + `kbdd_layout.sh` block | waybar `sway/language` |
| `feh --bg-scale wallpaper.jpeg` | `output * bg ~/dotfiles/scripts/misc/wallpaper.jpeg fill` (swaybg) |
| `xss-lock` + `i3lock -i locked.png` | swayidle + `swaylock -f -i ~/dotfiles/scripts/misc/locked.png` |
| `toggle-i3lock.sh` (xset/DPMS) | `scripts/sway/toggle-idle.sh`: stop/start swayidle, same state file and notifications |
| i3bar + i3blocks | waybar (modules below) |
| i3blocks `calendar.sh` + yad popup | waybar `clock` with a calendar tooltip |
| `pkill -RTMIN+1 i3blocks` after volume keys | removed; waybar's `pulseaudio` module updates live |
| `xclip` | `wl-clipboard` (`wl-copy` / `wl-paste`) |
| `i3-msg exit` in powermenu | `swaymsg exit` (in the copy under `scripts/sway/`) |
| `i3-sensible-terminal` | `ghostty` directly |
| `$mod+Shift+r restart` | `reload` (sway can't restart in place) |
| `tiling_drag modifier titlebar` | `tiling_drag enable` |
| `dex --autostart` (runs `/etc/xdg/autostart` + `~/.config/autostart`) | dropped; **explicit `exec` lines instead** *(builder's call, confirmed in review)*: `nm-applet --indicator`, `blueman-applet`, `update-notifier`, the Déjà Dup monitor, `remmina` tray applet, `xdg-user-dirs-gtk-update`. Skipped on purpose: `redshift-gtk` and `gammastep-indicator` (gammastep runs directly), `nvidia-settings` (X11-only, already uninstalled), `xapp-sn-watcher` (waybar has its own tray), snap-userd (snap handles it). The builder runs any entry only if its binary exists. |
| ibus (`ibus-daemon -drx --panel=/bin/false`) | dropped. Sway handles keyboard layouts itself. |
| gammastep (`adjustment-method=randr` in its config) | `exec gammastep -m wayland` (the flag overrides the shared config, which stays unchanged for i3) |
| flameshot (not bound in i3) | grim + slurp + wl-copy: `Print` = area to clipboard, `Shift+Print` = full screen to `~/Pictures/Screenshots/` |
| `nm-applet` | `nm-applet --indicator` (shows in waybar's tray) |
| polkit agent `/usr/lib/policykit-1-gnome/polkit-gnome-authentication-agent-1` | same (path confirmed on 26.04) |
| gnome-keyring exec | same |
| dunst | same (native Wayland) |
| — | **new:** `xdg-desktop-portal-wlr` for screen sharing in Brave, Slack, Discord and Meet, plus `xdg-desktop-portal-gtk` for file pickers, via `sway-portals.conf` |

### Bar (waybar)

- **Left:** `sway/workspaces`, `sway/mode`.
- **Right, in the same order as i3blocks today:** `network` (Wi-Fi name, or interface and IP; right-click copies the IP with `wl-copy`), `cpu`, `memory`, `pulseaudio`, `clock` (`%a %d/%m/%Y %H:%M`, calendar tooltip), `sway/language` (shows `us`/`il`/`ru` in `#00BFFF`), `tray`.
- **Style:** colors and fonts match the current i3bar (background `#1b1c27`, text `#ebb677`, separator `#af8360`, focused workspace `#783d38`/`#ebb677`, etc.; DejaVu Sans Condensed and Font Awesome 7, 12 pt).
- The workspace names keep their Font Awesome icons (`"1: "`, …). waybar shows the full name.

### Window rules

Rules match `app_id` for native Wayland windows and `class` for X11-layer windows. Expected values:

| App | Expected | Workspace / rule |
|---|---|---|
| Brave (main window) | `app_id="brave-browser"` | 1 |
| Brave Spotify web app | `app_id="brave-*-Default"` or title `Spotify` | 10 |
| VS Code | `app_id="code"` | 2 |
| Slack | `app_id="Slack"` | 3 |
| Discord | `app_id="discord"` | 3 |
| Steam | `class="steam"` (X11 layer) | 8 |
| Sober | `class="org.vinegarhq.Sober"` (X11 layer, or `app_id` if native) | 8, fullscreen |
| PPSSPP | `class="PPSSPPSDL"` or `app_id` | 8, fullscreen |
| mpv | `app_id="mpv"` | 9, focus |
| Jellyfin desktop | to confirm | 9, focus |
| Stremio 4.4.168 (flatpak) | `class="stremio"` (X11 layer expected) | 9, focus |
| Yad | `app_id="yad"` | floating |

**These are predictions.** The builder confirms each one with `swaymsg -t get_tree` (phase A) before writing the rules. Where an app could appear either way, the rule matches both.

i3's `window_role="browser"` match for Brave has no Wayland equivalent. The builder must find another way to tell the main window from the Spotify app window, such as `app_id` or title.

### Lock and idle

- `swayidle -w`:
  - `timeout 600 'swaylock -f -i …'`
  - `timeout 900 'swaymsg "output * power off"' resume 'swaymsg "output * power on"'`
  - `before-sleep 'swaylock -f -i …'`
  - `lock 'swaylock -f -i …'` (so `loginctl lock-session` from powermenu works)
- These timings are the builder's call. They approximate today's X11 defaults (blank after about 10 min).
- `$mod+l` locks. `$mod+Shift+l` toggles idle on/off, with the same notifications as today.

## Behavior changes the user should know about

- `$mod+Shift+r` reloads the config instead of restarting.
- The calendar is a hover tooltip on the clock instead of a click popup.
- Screenshots use `Print` and `Shift+Print` (new; nothing was bound in i3).
- **`$mod+space` only switches keyboard layout** (via `grp:win_space_toggle`). *(User decision.)* The user never used i3's `$mod+space focus mode_toggle` binding, so sway doesn't bind it. Above the input block, a comment lists suggested keys in case it's wanted later: `$mod+Shift+f`, `$mod+grave`.

## Test plan

**Phase A: nested sway, inside the running i3 session.** No logout needed.
1. Install `packages/sway`. Run `sway --unsupported-gpu` from a terminal in i3; it opens as a window.
2. Launch each app from the window-rules table inside it. Record its real `app_id`/`class` from `swaymsg -t get_tree`.
3. Check that waybar, rofi (run, drun, window, ssh, browser, powermenu), dunst, swaybg and clipboard copy/paste between a native and an X11-layer app all work.
4. i3 grabs `$mod` keys, so keybindings are tested in phase B. Use `swaymsg` commands here.
5. If nested sway doesn't render on NVIDIA, skip to phase B.

**Phase B: real sway login from GDM.** i3 stays one logout away. Every item must pass:
- Monitor runs at 3440x1440 @ 144 Hz (`swaymsg -t get_outputs`), with no flicker in Brave, Steam or a game.
- All keybindings from the i3 config, including the 10 workspaces, move/focus, resize mode and media keys.
- `us`/`il`/`ru` layout switching and the waybar indicator.
- Window rules: each app lands on its workspace.
- Lock: `$mod+l`, idle lock, unlock with password, lock before suspend, the idle toggle, and powermenu (lock, logout, suspend, reboot, shutdown).
- Screen sharing works in Brave (Google Meet) and Slack, both full screen and a single window.
- Audio: volume keys, mute, mic mute, the waybar volume module, and Bluetooth (Buds2).
- Tray: nm-applet and blueman-applet show up and work.
- Night light toggles on and off.
- Screenshots: both bindings.
- Video: mpv and Stremio play smoothly. Steam game, Sober and PPSSPP go fullscreen on workspace 8.
- Suspend and resume work, with no black screen after resume (a known NVIDIA risk; `NVreg_PreserveVideoMemoryAllocations=1` is already set).
- Electron apps (Slack, Discord, VS Code) and Brave run natively on Wayland, with sharp text and working input. Keep a note of any that stay on the X11 layer.
- `gnome-keyring` works (VS Code and Slack stay logged in) and polkit prompts appear.

**Phase C: daily use.** Use sway as the main session for about a week, with i3 still available. Fix what comes up. After that, the user decides whether to make sway the default and merge `sway` into `main`.

## When a phase B item can't pass *(user decision)*

A failure that can't be fixed with Ubuntu's archive is **accepted as a known issue**, not a hard stop and not a reason for a PPA. The builder records it in a "Known issues" section of this doc (symptom, cause if known, workaround), and the user decides at the end of phase C whether any of them is a dealbreaker. Already accepted:
- **A black screen after waking from suspend** also happens today on i3/X11, so it isn't a regression.
- **Sharing a single window** only needs to be as good as today. In i3, Discord's single-app share only showed windows on Discord's own workspace. The portal-based share in sway is expected to be equal or better.

## Who tests what

- **Phase A (nested):** the builder (Claude) runs it and records the real IDs.
- **Phase B (real login):** the **user** runs the hands-on checks, such as keybindings, Meet/Slack sharing, the Buds2 and suspend. The builder supplies a checklist with exact steps and pass criteria, fixes failures between rounds, and reads logs (`journalctl --user -b`, `~/.local/state/sway.log` if logging is enabled in the wrapper) over SSH or from i3.

## Calls made by the designer (check these)

- `dex` replaced with an explicit startup list (above).
- Hiding Ubuntu's stock sway session entry; ours is named "Sway (NVIDIA)".
- Screenshot keys `Print` / `Shift+Print`.
- Idle: lock at 10 min, screen off at 15 min.
- Copies of `powermenu.sh` and `toggle-nightlight.sh` under `scripts/sway/` instead of editing the shared ones.
- Small, additive edits to `.zshrc_functions` (prefer `wl-copy`) and `main.sh` (new menu entry).

## Left to the builder

- Exact output and `app_id`/`class` values, confirmed by testing.
- Idle timings, the waybar module formats and icons, and the CSS details within the given palette.
- Any NVIDIA environment variables, added only if a test shows a need.
- Whether `brave-flags.conf` moves into dotfiles.
- How the "Sway setup" step in `main.sh` is structured, as long as the existing menu options keep working unchanged.

## Measured IDs (phase A, 2026-12-19)

Measured in nested sway 1.11 with `swaymsg -t get_tree`.

| App | app_id (native Wayland) | notes |
|---|---|---|
| Brave main window | `brave-browser` | xdg_shell |
| Brave Spotify web app | `brave-pjibgclleladliembfgfagdaldikeohf-Default` | title "Spotify - Web Player: Listen to Music, Podcasts, and Audiobooks Online"; landed on ws10 (measured in real session) |
| VS Code | `com.microsoft.VSCode` or `code` | app_id not stable: both observed (different instances); rule matches either; XWayland class `Code` |
| Slack | `slack` | i3 used class `slack` |
| Discord | `discord` | |
| mpv | `mpv` | |
| Stremio 4.4.168 flatpak | `com.stremio.stremio` | native Wayland (Qt), i3 class `Stremio\|stremio` |
| Sober flatpak | `org.vinegarhq.Sober` | native Wayland |
| Steam | not measured (always XWayland) | class `steam` |
| Thunar | `thunar` | no rule needed |
| Ghostty | `com.mitchellh.ghostty` | no rule needed |
| Yad | `yad` | already handled in config/sway/config |

Notes:
- Jellyfin desktop and PPSSPP are dropped (user decision); no rules for them.
- Nested sway needed `WLR_RENDERER=vulkan` on NVIDIA (GLES2 fails with "EGLImage not supported / Failed to create FBO"). This is a nested-only issue; see Phase B results.
- The flatpak NVIDIA GL extension had to be updated to 580-196-07 after the driver upgrade (fixed with `flatpak update`).
- sway splits commands on commas, so `exec` arguments containing commas (gnome-keyring `--components=pkcs11,secrets,ssh`) must be quoted.

## Phase B results (2026-12-19)

- Real DRM login from GDM works with the default GLES2 renderer. No `WLR_RENDERER` is needed; the Vulkan requirement was nested-only.
- A stale `xdg-desktop-portal` from an i3 session survives when the user manager outlives the session, so portals kept the dead i3 environment. Fixed in `autostart.sh` (import env, then restart the portals) and in the session wrapper, which clears the session env after sway exits.
- Brave rendered black pages because of `enable-vulkan` in the user profile's `brave://flags`. It was removed by hand from Brave's "Local State". This is not managed by dotfiles; do not re-enable it.
- The flatpak NVIDIA GL extension must match the host driver. Run `flatpak update` after every driver upgrade.
- Per the user: the bar is at the bottom, and no window has a title bar (`default_border pixel 1`).
- The Spotify `app_id` was measured on the real session and is used in `rules.conf`.

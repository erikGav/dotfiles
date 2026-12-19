# Sway phase B checklist (real login)

Tick each box. For any ✗, write one line on what happened and send it to Claude.

## 0. Before you log out of i3

- [ ] Save your work. Logging out of i3 closes every i3 window, **including this Claude Code session**.
- [ ] Getting Claude back once you're in sway: press `$mod+Return` (Ghostty), run `cd ~ && claude --continue`. If sway won't start at all, use SSH from another device, or log back into i3, and run the same command there.
- [ ] Log out of i3: `$mod+Shift+e` → logout. At the login screen, click your name → **gear icon** (bottom right) → **Sway (NVIDIA)** → password.

## 1. Does it start?

- [ ] The desktop appears with wallpaper and waybar, with no black screen.
  - **If the screen is black or you're thrown back to the login screen:** log into i3 instead and tell Claude. The log is at `~/.local/state/sway/sway.log`. The likely fix is `WLR_RENDERER=vulkan`; nested testing on this GPU already needed it.
- [ ] Brave, Slack (Sunday–Thursday, 08:00–19:00) and nm-applet/Bluetooth in the tray all start on their own.
- [ ] `swaymsg -t get_outputs | grep -E 'current_mode|refresh' -A3` shows **3440x1440** at about **144 Hz**.

## 2. Keys (same as i3)

- [ ] `$mod+1` … `$mod+0` switch workspaces. Waybar highlights the active one in dark red (`#783d38`).
- [ ] `$mod+Shift+1` … `$mod+Shift+0` move a window. `$mod+Ctrl+Left/Right` go to the previous/next workspace.
- [ ] `$mod+Arrows` move focus; `$mod+Shift+Arrows` move a window. `$mod+h`/`$mod+v` set the split direction; `$mod+f` toggles fullscreen.
- [ ] `$mod+r` enters resize mode; arrows resize; `Esc` leaves.
- [ ] `$mod+Shift+space` floats/unfloats a window. `$mod+a` focuses the parent.
- [ ] `$mod+Return` opens Ghostty. `$mod+Shift+q` closes the window.
- [ ] `$mod+d` opens rofi run, `$mod+Shift+d` opens apps, `$mod+Tab` opens the window switcher, `$mod+s` the browser bookmarks, `$mod+Shift+s` SSH, `$mod+e` Thunar, `$mod+Ctrl+e` the file manager menu.
- [ ] `$mod+Shift+c` (or `$mod+Shift+r`) reloads the config with no error bar.

## 3. Keyboard layouts

- [ ] `Win+Space` cycles us → il → ru, and waybar shows `us` / `il` / `ru` in light blue.
- [ ] Hebrew and Russian letters type correctly in Ghostty and Brave.

## 4. Windows land on the right workspace

- [ ] Brave → `1`, VS Code → `2`, Slack/Discord → `3`, Steam/Sober → `8` (Sober fullscreen), mpv/Stremio → `9` (and get focus).
- [ ] **Spotify web app → `10`.** Also open it and run this, then send Claude the output:
  `swaymsg -t get_tree | jq -r '.. | select(.app_id? // "" | test("^brave-")) | .app_id + "  " + .name'`
  (needed to narrow the Spotify rule).

## 5. Lock, idle and power

- [ ] `$mod+l` locks with the lock image, and your password unlocks it.
- [ ] Leave the machine idle for 10 min: it locks. At 15 min the screen turns off. Moving the mouse turns it back on.
- [ ] `$mod+Shift+l` shows "Disabled ⛔", and the machine no longer locks when idle. Press it again: "Enabled ✅".
- [ ] `$mod+Shift+e` power menu: lockscreen works; logout returns to the login screen; reboot and shutdown ask for confirmation.
- [ ] Suspend from the power menu, then wake. Note whether the screen comes back. A black screen is a **known issue**, since it happens on i3 too; still say whether it happened.

## 6. Audio and Bluetooth

- [ ] The volume up/down/mute keys work, and waybar's volume number follows them.
- [ ] The mic mute key works.
- [ ] Galaxy Buds2 connect from the tray (Bluetooth) and play audio (SBC is expected).

## 7. Screen sharing and screenshots

- [ ] Google Meet in Brave: sharing the **entire screen** works, and the other side sees it.
- [ ] Sharing **one window** works in Meet, Slack or Discord. If it can't, that's a known issue; note it.
- [ ] `Print`: select an area → it's in the clipboard (paste into Slack).
- [ ] `Shift+Print`: a file appears in `~/Pictures/Screenshots/`.

## 8. Apps and look

- [ ] Brave, VS Code, Slack and Discord text is sharp, not blurry (they're running natively on Wayland).
- [ ] Scroll and type in each for a minute, checking for flicker or input lag.
- [ ] mpv and Stremio play video smoothly. A Steam game and Sober run fullscreen on `8` without flicker.
- [ ] `$mod+End` toggles the night light, with a notification.
- [ ] The GTK theme (Material-Black-Mango) shows in Thunar.
- [ ] VS Code and Slack stay logged in (gnome-keyring). An admin action (for example in Thunar) shows a password prompt (polkit).
- [ ] Clipboard: copy in Ghostty, paste in Brave, and the other way.

## Going back to i3 at any time

`$mod+Shift+e` → logout → gear icon → **i3**. Nothing in i3 was changed.

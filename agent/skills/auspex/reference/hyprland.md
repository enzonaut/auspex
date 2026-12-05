# Hyprland

Hyprland is a 2nd SDDM session beside Plasma. SDDM preselects Hyprland.
Plasma is the fallback for 1 login. `auspex facts` tells which session runs
now.

Check `reference/targets.md` before you edit: if a file has no manifest row,
it is not installed.

## Where each setting goes

| Setting | Folder |
|---|---|
| Monitors, binds, gaps, window rules, env vars, autostart | `config/hypr/` |
| Idle and lock | `config/hypr/` (hypridle and hyprlock files) |
| Look: border, gaps, rounding, group bar, animation, background | `templates/hypr/theme.lua.tpl` (rendered from the palette) |
| Wallpaper | `templates/hypr/hyprpaper.conf.tpl`; the PNG is `themes/avgvr/generated/wallpaper.png` |
| Bar | `config/waybar/` |
| Notifications | `templates/mako/` |
| Launcher | `templates/fuzzel/` |
| Browser keyring flags | `config/browser-flags/` |

The config format follows Hyprland 0.57.

## Fixed values

- Monitor `DP-2`, `5120x2160@165`, position `0x0`, scale `1`. VRR off.
  Tearing off.
- NVIDIA env vars live only in the Hyprland config, so KDE does not see them.
- Idle: lock after 10 minutes, display off after 15 minutes. No suspend,
  because the machine runs fleet workers.

## Look and wallpaper

`hyprland.lua` loads the rendered `~/.config/hypr/theme.lua` and starts
`hyprpaper` with the other `hl.exec_cmd` lines. Change colors, border width,
radius and motion in `themes/avgvr/colors.toml`, not in the template. Border
1 px (bronze active, `border` inactive), rounding 0, no shadow, no blur,
gaps 6 in and 12 out. `hyprpaper` is the only resident process the theme
adds. Never edit `theme.lua`, `hyprpaper.conf` or the wallpaper in `~/`: they
are render or copy targets.

## Reload

The hook `hooks/post-apply.d/10-reload-hyprland` runs `hyprctl reload` after
an apply that changes a `hypr` target, if Hyprland runs. The hook
`hooks/post-apply.d/30-mako` reloads mako. Waybar reloads on its own when its
file changes.

## Read the live state

These commands are level 1:

- `hyprctl -j monitors`, `hyprctl -j clients`, `hyprctl -j workspaces`.
- `journalctl --user -b` for errors.

## Locked out of the lock screen

Do not reboot. Cause and evidence: `ai_docs/plans/lock-unlock-fix/diagnosis.md`.

hyprlock ignores keys while the field shows `CHECKING · WAIT` (about 2 s after
Enter). Wait for it to clear, then type the password again. An empty Enter does
nothing. After 3 failures in 15 minutes, pam_faillock locks the account for
600 s, and then the correct password also fails. The fail text shows the time
that is left.

If the lock screen does not accept the password:

1. Press Ctrl+Alt+F3 and log in on the TTY.
2. Clear the faillock tally: `faillock --user $USER --reset` (faillock(8)). If
   it fails with a permission error, run it with `sudo`.
3. Unlock: `pkill -USR1 hyprlock` (pkill(1)), or
   `kill -USR1 "$(pgrep -x hyprlock)"` (kill(1)). hyprlock unlocks on SIGUSR1.
   `loginctl unlock-session <id>` (loginctl(1), id from
   `loginctl list-sessions`) is not reliable: hyprlock 0.9.7 has no handler
   for the logind Unlock signal.
4. Press Ctrl+Alt+F1 or Ctrl+Alt+F2 to go back to the Hyprland session.

The faillock limits are in `/etc/security/faillock.conf` (faillock.conf(5)):
`deny`, `fail_interval`, `unlock_time`. A change there is a system step.

## Window rules

Find the class with `hyprctl -j clients` before you write a rule. Games keep
the defaults, except `idleinhibit fullscreen`. Launchers and dialogs float.

## The herdr app

The herdr app is the only terminal. `herdr-desktop.service` starts it at
login (see "herdr desktop" below). The window rule `class = "^herdr-app$"`
tiles it on workspace 1.

Confirm the class with `hyprctl clients -j`. If the class is not `herdr-app`,
change the class in the bind, the window rule and `bin/auspex-check-hyprland-rules`.

## herdr desktop

- `herdr-desktop.service` runs the herdr app. Only the Hyprland hooks start
  and stop it (`hyprland.start`, `hyprland.shutdown`). Never enable it.
- New windows open on the active workspace and tile. No hook moves them.
  On workspace 1, the herdr app is the first tile. A window floats only
  through `SUPER + V` or a window rule.
- Workspace 1 has no gap and no border only while the herdr app is its 1
  tile (rule `r[1-1]w[tv1]`). With 2 or more tiles it has the normal gaps.
- `SUPER + Return` goes home to the herdr app.
- `SUPER + Arrows` or `SUPER + H/J/K/L` moves focus. Add `SHIFT` to swap
  the window in that direction.
- `SUPER + left drag` moves a window. `SUPER + right drag` resizes it.
- `SUPER + Escape` locks the screen. `SUPER + L` is a focus key.
- `SUPER + Q` does not close the herdr app. It shows a hint.
- `SUPER + /` shows all keys. The herdr app palette item "Show desktop keys"
  shows the same list.

## Keys list

Put a label line `-- key: <KEYS> | <TEXT>` before each new `hl.bind(`. Then
run `auspex keys render`. `auspex check keys` fails when `keys.txt` or
`keys-data.js` is out of date.

## Tiling layout

The layout is `equator` (`config/hypr/equator.lua`):

- 1 window: it fills the work area.
- 2 windows: 2 columns side by side.
- 3 windows: top-left, top-right, bottom full width.
- 4 windows: the 4 corners.
- 5 windows: 3 on top, 2 on the bottom.
- 6 windows: 3 on top, 3 on the bottom.

## Refresh rate questions

"Why is my game at 60 Hz" is often the monitor mode or the game's own
setting. Check `hyprctl -j monitors` (Hyprland) or `kscreen-doctor -o` (KDE),
then the game's display settings, before you change any file.

## Packages

The packages are in `packages/` and need a system step. See
`reference/system-steps.md`.

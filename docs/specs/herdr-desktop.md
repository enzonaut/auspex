# herdr desktop

- Status: draft for build.
- Ticket: `ai_docs/plans/herdr-desktop/brief.md` (operator, 2026-12-03).
- Base specs: `docs/specs/auspex-foundation.md` (here "foundation") and `docs/specs/avgvr-theme.md` (here "theme spec").
- Depends on T-1: the launcher key moves from SUPER+D to SUPER+Space. This spec uses SUPER+Space as the launcher key.
- Machine facts in this spec were read on 2026-12-03 without sudo. Section 3 lists them.

## 0. Terms

- **herdr app**: the GUI program `herdr-app` (`~/.local/bin/herdr-app`). Its window class is `herdr-app`.
- **herdr core**: the process that holds the terminals (`hc-hold-*.service` units). It is separate from the herdr app. When the herdr app window closes or crashes, the terminals and the agents in them stay alive.
- **Home**: workspace 1. The herdr app is its first tile.
- **Home key**: SUPER+Return.
- **Keys list**: the file that `auspex keys render` makes from the real bind config. It is the only source of the SUPER+/ overlay and of the Keys view in the herdr app.
- **Desktop unit**: the new systemd user unit `herdr-desktop.service`. It runs the herdr app and starts it again after an exit or a crash.

## 1. Requirements summary

| ID | Requirement | Section |
|---|---|---|
| R1 | The herdr app fills workspace 1. While it is the only tile, workspace 1 has no border, no gaps, no rounding and no shadow. With 2 or more tiles, workspace 1 has the normal gaps and borders. | 5 |
| R2 | A stray close does not remove the herdr app. After an exit or a crash, it comes back in 1 to 2 seconds. | 4, 6 |
| R3 | SUPER+Return goes to the herdr app from any workspace, and starts it when it is not running. | 7 |
| R4 | A new window opens on the active workspace and tiles with the equator layout. A window floats only through SUPER+V or a window rule. Keys move focus, swap windows, and move or resize them with the mouse. (Changed 2026-12-03.) | 5.3 |
| R5 | SUPER+/ shows all desktop keys. The herdr app has a Keys view with the same list. Both come from the bind config, and a check fails when they drift. No new daemon. | 8 |
| R6 | Hyprland is the default session on the SDDM login screen. KDE Plasma stays installed and stays selectable. No auto-login. | 9 |
| R7 | While the herdr app starts at login, the operator sees the AVGVR wallpaper, waybar and a "Starting herdr" notification, not an empty black screen. | 10 |
| R8 | The KDE config does not change. The Plasma session does not start the desktop unit. | 4.4, 12 |
| R9 | No new resident daemon. Use only installed tools: systemd user units, fuzzel, mako, waybar, Hyprland Lua hooks. | all |

## 2. Repo layout (new and changed)

```
config/hypr/hyprland.lua            changed: autostart, binds, workspace rule, hooks, bind labels
config/hypr/keys.txt                new, generated: the keys list (auspex keys render)
config/herdr-app/mods/auspex-keys/  new: mod.json, main.js, keys-data.js (generated)
systemd/user/herdr-desktop.service  new: the desktop unit
bin/auspex-keys                     changed: also makes keys.txt and keys-data.js
bin/auspex-check-keys               changed: FAIL text only
bin/auspex-check-hyprland-rules     changed: checks for the new rules and hooks
manifest/user.tsv                   changed: 5 new copy rows (section 11)
system/files/avgvr/sddm/Main.qml    changed: default session is hyprland.desktop
system/files/avgvr/SHA256SUMS       changed: new hash for sddm/Main.qml
tests/hyprland.bats                 changed: tests for the new lines (section 13)
tests/keys.bats                     changed or new: drift tests for the keys list
agent/skills/auspex/reference/hyprland.md   changed: home, desktop unit, keys list
```

No file under `config/kde/` changes. No system step is added. Step 060 is applied again because the SDDM theme changes (section 9.3).

## 3. Machine facts

Read on 2026-12-03 without sudo.

- Hyprland 0.57.2 with the Lua config. The API stubs are at `/usr/share/hypr/stubs/hl.meta.lua`.
  - Events: `hyprland.start`, `hyprland.shutdown`, `window.open`, `window.close`, `window.destroy`, `window.move_to_workspace`, `workspace.active`.
  - `hl.workspace_rule(spec)` takes `workspace`, `gaps_in`, `gaps_out`, `border_size`, `no_border`, `no_rounding`, `no_shadow`, `decorate`, `persistent`, `default`, `on_created_empty`, `monitor`, `layout`.
  - `hl.get_active_window()` returns an `HL.Window` or nil. `HL.Window` has `class`, `initial_class`, `title`, `address`, `floating`, `workspace` (an `HL.Workspace`).
  - `hl.timer(fn, { timeout = ms, type = "oneshot" })` exists.
- Session files in `/usr/share/wayland-sessions/`:
  - `hyprland.desktop`, `Exec=/usr/bin/start-hyprland`.
  - `hyprland-uwsm.desktop`, `TryExec=uwsm`. **uwsm is not installed**, so SDDM hides this session.
  - `plasma.desktop`.
- SDDM 0.21.0. `/etc/sddm.conf.d/` holds only `zz-auspex-avgvr.conf` (`[Theme] Current=avgvr`). `/var/lib/sddm/state.conf` is readable only by root.
- The AVGVR theme `Main.qml` sets `property int sessionIndex: sessionModel.lastIndex` (line 13). So SDDM preselects the session of the last login. The operator logged into Plasma, so Plasma is preselected. This is the verified root cause in the brief.
- The herdr app on Linux quits when its window closes. When it runs from a launcher, it shows as a transient unit `app-herdr\x2dapp@<id>.service`. Its terminals run in herdr core and survive the quit.
- `herdr-app do <command>` controls the running app: `mod.open(name)`, `tab.new(..., mod, ...)`, `app.help`, `app.palette`, `app.restart`. A mod is trusted JS in `mods/<name>/main.js`, described by `mod.json`.
- Today, `config/hypr/hyprland.lua`:
  - line 32 starts the app with `hl.exec_cmd("[workspace 1 silent] herdr-app")`;
  - line 35 binds SUPER+Return to a `hyprctl clients -j | jq` test that focuses or starts the app;
  - line 74 has the rule `{ match = { class = "^herdr-app$" }, tile = true, workspace = "1" }`.
- `tests/hyprland.bats` lines 190 to 204 grep the lines 32, 35 and 74. Those tests change with this spec (section 13).

## 4. The desktop unit (answers brief question 1)

### 4.1 Choice

The herdr app runs from a systemd user unit with `Restart=always`. Hyprland starts the unit at login and stops it at logout.

| | systemd user unit (chosen) | Hyprland only (`hl.on("window.destroy")` or a shell loop) |
|---|---|---|
| Crash restart | yes, `Restart=always` | the shell loop: yes; the Lua hook: only if the window closes, not if the app hangs before it maps |
| Rate limit | yes, `StartLimitBurst` stops a crash loop | no; the operator must write one |
| Logs | `journalctl --user -u herdr-desktop` | none, or a hand-made log file |
| Clean stop at logout | `systemctl --user stop` from the shutdown hook | the shell loop keeps spinning after logout until it fails |
| Daemon | none new; the user systemd manager already runs | none |
| Cost | the unit is not tied to a session target, because plain `hyprland.desktop` does not start `graphical-session.target`. Hyprland must start and stop it by hand (4.3). | – |
| Risk | the unit can start in Plasma if someone starts it by hand there. Section 4.4 blocks this. | – |

The systemd unit wins on logs, rate limit and clean stop. Its cost is 3 lines in `hyprland.lua`.

### 4.2 Unit file

`systemd/user/herdr-desktop.service`, copied to `~/.config/systemd/user/herdr-desktop.service`:

```ini
[Unit]
Description=herdr app as the auspex Hyprland home screen
# No WantedBy and no PartOf: only hyprland.lua starts and stops this unit.
StartLimitIntervalSec=60
StartLimitBurst=5

[Service]
Type=simple
# Run only inside Hyprland, and only when its Wayland socket exists.
ExecCondition=/bin/sh -c 'test -n "$HYPRLAND_INSTANCE_SIGNATURE" && test -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY"'
ExecStart=%h/.local/bin/herdr-app
Restart=always
RestartSec=1
# The herdr app is a GUI; it does not own the terminals. Stop it quickly.
TimeoutStopSec=5
```

- The unit has no `[Install]` section. `auspex apply` copies it (the same path as `auspex-update-check.service`). It is never enabled. `auspex apply` does not run `systemctl --user daemon-reload` today (no file in `bin/` or `lib/` runs it). systemd loads a new unit file on demand, but a changed one needs a reload, so the start command in 4.3 runs `daemon-reload` first.
- `Restart=always` restarts after a clean quit (the in-app quit, or the window close) and after a crash.
- After 5 starts in 60 s, systemd stops the restarts and marks the unit failed. The operator then sees no herdr window, and SUPER+Return starts the unit again (section 7), because it runs `systemctl --user reset-failed` first.
- `HYPRLAND_INSTANCE_SIGNATURE` and `WAYLAND_DISPLAY` reach the user manager through the existing autostart line `dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP`. That line must also pass `HYPRLAND_INSTANCE_SIGNATURE` (section 6.1).
- **Verify at build:** that a failed `ExecCondition` puts the unit in the "condition failed" state and does not trigger `Restart=always`. If it does trigger a restart, the rate limit still stops it after 5 tries; then change the guard to an `ExecStartPre` that fails, so that the rate limit is the stop.

### 4.3 Start and stop from Hyprland

- `hyprland.start`: import the environment, then `systemctl --user daemon-reload; systemctl --user reset-failed herdr-desktop.service; systemctl --user start herdr-desktop.service`. This replaces line 32.
- `hyprland.shutdown`: `systemctl --user stop herdr-desktop.service`.
- SUPER+SHIFT+E (exit): a Lua function that runs the stop command and then `hl.dsp.exit()`. The shutdown hook also stops it, but the bind does it first, so the app is not restarted into a dying compositor.
- When Hyprland crashes, the shutdown hook may not run. Then the herdr app loses its Wayland connection and exits. The `ExecCondition` fails because the socket is gone, or the rate limit stops it. The next Hyprland start resets and starts it again.

### 4.4 Plasma

- The unit has no `[Install]` and no `WantedBy=`, so nothing in a Plasma login starts it.
- The `ExecCondition` needs `HYPRLAND_INSTANCE_SIGNATURE`. Plasma does not set it, so a manual start in Plasma does nothing.
- In Plasma, the operator still starts the herdr app from the KDE launcher as today. That is a separate transient unit, not the desktop unit.

### 4.5 The terminals

The terminals and agents run in herdr core, not in the herdr app. A restart of the desktop unit does not stop them. After a restart, the herdr app reconnects to herdr core and shows the same spaces and tabs. **Verify at build:** after `systemctl --user restart herdr-desktop`, `herdr-app ls` lists the same spaces as before.

## 5. Home: workspace 1

### 5.1 Workspace rule

Add next to the window rules:

```lua
hl.workspace_rule({ workspace = "1", persistent = true })
hl.workspace_rule({
  workspace = "r[1-1]w[tv1]",
  gaps_in = 0, gaps_out = 0,
  border_size = 0, no_rounding = true, no_shadow = true,
})
```

- `r[1-1]w[tv1]` selects workspace 1 while it has 1 visible tiled window. With 2 or more tiles, workspace 1 has the theme gaps and borders.
- Other workspaces keep the theme gaps and borders.
- `persistent = true` keeps workspace 1 alive when it is empty for a short time during a restart.

### 5.2 Window rule

Keep the herdr app rule at line 74 unchanged: `{ match = { class = "^herdr-app$" }, tile = true, workspace = "1" }`. It puts each herdr app window on workspace 1, also when the desktop unit restarts it while the operator is on another workspace. The rule does not use `silent`, so the restart does not pull the operator away (**verify at build**: if the rule switches the view to workspace 1, add `silent` to the workspace value).

### 5.3 Apps open where the operator is

Changed 2026-12-03. The operator said: "opening a new thing from super+space puts it in its own workspace. sounds like you did not do what i wanted oringinally" and "open where i am but follow the tile. i will enter the hotkey if i want floating."

- No hook moves windows. The `window.open` and `window.move_to_workspace` hooks that moved tiled windows from workspace 1 to workspace 2 are removed.
- A new window opens on the active workspace and tiles with the equator layout. On workspace 1, the herdr app is the first tile.
- A window floats only through SUPER+V or a window rule (file dialogs, portals, pavucontrol, blueman, nm, Steam dialogs).
- Keys that move windows:

| Key | Action |
|---|---|
| SUPER + Left/Right/Up/Down, SUPER + H/J/K/L | Focus the window in that direction |
| SUPER + SHIFT + Left/Right/Up/Down, SUPER + SHIFT + H/J/K/L | Swap the window in that direction |
| SUPER + left mouse drag | Move the window |
| SUPER + right mouse drag | Resize the window |
| SUPER + Escape | Lock the screen (was SUPER+L) |

- The Lua layout swaps the window order natively, so `equator.lua` needs no change for swap.

### 5.4 Fullscreen

The herdr app on workspace 1 is tiled and alone, so it fills the monitor except for waybar. SUPER+F still makes it fullscreen over waybar when the operator wants that.

## 6. Stray close

### 6.1 SUPER+Q

SUPER+Q becomes a Lua function:

```lua
hl.bind("SUPER + Q", function()
  local w = hl.get_active_window()
  if w and w.class == "herdr-app" then
    hl.exec_cmd("notify-send -a auspex -t 2500 'herdr stays open' 'Close a tab inside herdr. SUPER+/ shows all keys.'")
    return
  end
  hl.dispatch(hl.dsp.window.close())
end)
```

- **Verify at build:** the Lua form that runs a dispatcher inside a function (`hl.dispatch(...)` or calling the dispatcher value). Use the form that the stubs and a live test confirm.
- The autostart line becomes `dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE` (section 4.2).

### 6.2 Other ways to close

| Way | What happens |
|---|---|
| SUPER+Q on the herdr app | nothing; a mako hint shows (6.1) |
| The in-app quit command or a window close request | the app exits; the desktop unit starts it again in 1 s |
| A crash | the same as above; the journal has the reason |
| `systemctl --user stop herdr-desktop` | the app stays stopped until SUPER+Return or the next login |
| 5 exits in 60 s | the unit fails and stays stopped; SUPER+Return resets and starts it |

## 7. Home key

SUPER+Return stays the home key. It becomes a Lua function:

```lua
hl.bind("SUPER + Return", function()
  hl.dispatch(hl.dsp.focus({ workspace = "1" }))
  if #hl.get_windows({ class = "herdr-app" }) == 0 then
    hl.exec_cmd("systemctl --user reset-failed herdr-desktop.service; systemctl --user start herdr-desktop.service")
  end
end)
```

- It goes to workspace 1 from any workspace. Because only the herdr app is on workspace 1, focus lands on it.
- When the herdr app is not running, it starts the desktop unit. It never runs a second `herdr-app` process outside the unit.
- The `hyprctl clients -j | jq` test at line 35 goes away. jq is no longer needed for this bind.

## 8. Discoverable keys (answers brief question 3)

### 8.1 Source: labels on the binds

Each `hl.bind` line in `config/hypr/hyprland.lua` gets a label comment on the line before it:

```lua
-- key: SUPER + Return | Go home to herdr
hl.bind("SUPER + Return", function() ... end)
-- key: SUPER + Space | Open an app (launcher)
hl.bind("SUPER + Space", hl.dsp.exec_cmd("fuzzel"))
```

- A bind made in a loop has 1 label for the whole loop: `-- key: SUPER + 1..9 | Go to workspace 1 to 9`.
- Media and brightness keys share 1 label: `-- key: Media keys | Volume, mute, play, brightness`.
- `auspex keys render` already writes `agent-binds.lua` from `config/agent-keys.conf`. It also writes the label line there: `-- key: SUPER + ALT + A | Open a Claude agent window`.
- The label text uses Simplified Technical English and is at most 40 characters.

### 8.2 Generator

`bin/auspex-keys` gets 2 more made files. `MADE=(... config/hypr/keys.txt config/herdr-app/mods/auspex-keys/keys-data.js)`.

1. It reads `config/hypr/hyprland.lua` and the `agent-binds.lua` text that it makes itself.
2. For each line `-- key: <KEYS> | <TEXT>`, it adds a row. Rows keep the file order.
3. It fails when an `hl.bind(` line has no label line before it. It fails when a label has no `hl.bind(` line after it (a loop label is followed by a `for` line, which is accepted).
4. It writes:
   - `config/hypr/keys.txt`: 1 row per line, `<KEYS padded to 22>  <TEXT>`. This is the fuzzel input.
   - `config/herdr-app/mods/auspex-keys/keys-data.js`: `export const KEYS = [ ["SUPER + Return", "Go home to herdr"], ... ];`.
5. Both files start with the "Made by auspex keys render. Do not edit." header.

The existing `auspex check keys` (`bin/auspex-check-keys`) compares each made file with the `--print` output. With the 2 new files in `MADE`, the check fails when a bind or label changes and nobody ran `auspex keys render`. This is the drift guard. Change its FAIL text "differs from config/agent-keys.conf" to "is out of date", because the source is now also `hyprland.lua`.

### 8.3 SUPER+/ overlay (no daemon)

```lua
-- key: SUPER + / | Show all keys
hl.bind("SUPER + slash", hl.dsp.exec_cmd("pidof fuzzel || fuzzel --dmenu --prompt 'Keys  ' --width 60 --lines 20 < ~/.config/hypr/keys.txt"))
```

- fuzzel is installed and already themed AVGVR. It opens, shows the list, and lets the operator type to filter. Escape closes it. It is a one-shot process, not a daemon.
- The selection is not run. The list is for reading only.
- `pidof fuzzel ||` stops a second fuzzel when the operator presses the key 2 times.
- The key name `slash` must be verified with `wev` or the Hyprland key log at build. On a layout where / needs SHIFT, the bind is still `SUPER + slash` because Hyprland matches the keysym.

### 8.4 Keys view in the herdr app

New mod `config/herdr-app/mods/auspex-keys/`:

- `mod.json`: `{ "place": "none", "title": "Keys", "palette": [ { "title": "Show desktop keys", "do": "mod.open auspex-keys" } ] }`. **Verify at build** the exact `palette` entry format against `~/.config/herdr-app/AGENTS.md` and `herdr-app check auspex-keys`.
- `main.js`: imports `KEYS` from `./keys-data.js` and draws a 2-column list (keys, text) with the AVGVR theme tokens, in the same gpui-kit style as `avgvr-spaces/main.js`. It adds 3 fixed rows at the top from herdr itself: "<palette key> | Command palette (herdr)", "<help key> | herdr's own keys", and "SUPER + / | This list anywhere". The builder reads the real keys of the `app.palette` and `app.help` commands from the herdr app and puts them in place of `<palette key>` and `<help key>`. All other herdr app keys show in `app.help`; this mod does not copy them, so they cannot drift.
- How the operator opens it:
  - From the command palette: "Show desktop keys". This runs `mod.open auspex-keys`, which toggles the mod as an overlay.
  - As a tab: the mod is added once to the default layout `config/herdr-app/layouts/avgvr.json` as a tab named "Keys" in the first space. **Verify at build:** that a layout can place a mod tab. If it cannot, the palette entry is the only path and the spec still meets R5 through SUPER+/.
- **Verify at build:** that a mod can import a relative file (`./keys-data.js`). If it cannot, the generator writes the whole `main.js` from a template `templates/herdr-app/auspex-keys.js.tpl` in place of `keys-data.js`.

### 8.5 First-run hint

The "Starting herdr" notification (section 10) also says "SUPER+/ shows all keys". So the operator learns the 1 key that shows all other keys.

## 9. Default login session (answers brief question 2)

### 9.1 Which session file

`hyprland.desktop`. `hyprland-uwsm.desktop` needs uwsm, which is not installed, so SDDM does not list it. Installing uwsm would add a session manager; the brief asks for no new resident parts. Do not use it.

### 9.2 Which file sets the default

The AVGVR SDDM theme, `system/files/avgvr/sddm/Main.qml`.

- `sddm.conf` has no key for a default session without auto-login. `[Autologin] Session=` works only with auto-login, which the operator rejected.
- `/var/lib/sddm/state.conf` holds the last session. It is SDDM's private state; SDDM writes it at each login, so a file auspex writes there is lost at the next Plasma login.
- The theme decides which session index is selected when the screen opens. So the theme is the correct place.

### 9.3 Change

In `Main.qml`, line 13 becomes a function that finds `hyprland.desktop` in `sessionModel`:

```qml
property int sessionIndex: defaultSession()

function defaultSession() {
    for (var i = 0; i < sessionRepeater.count; i++) {
        if (sessionRepeater.itemAt(i).file.indexOf("hyprland.desktop") !== -1)
            return i
    }
    return sessionModel.lastIndex
}
```

- The existing `Repeater` over `sessionModel` gets `property string file: model.file` on its delegate, next to the name.
- **Verify at build:** that `model.file` holds the file name (SDDM 0.21 has the roles `file`, `name`, `exec`, `comment`). Test it with `sddm-greeter-qt6 --test-mode --theme <dir>` (theme spec 6.4).
- If `hyprland.desktop` is not found (Hyprland removed), the theme falls back to `lastIndex`, as today.
- Plasma stays in the list. The operator selects it with the existing session control (`stepSession()`, arrow keys) for 1 login. At the next login, Hyprland is preselected again. This is intended: Hyprland is the default; Plasma is the fallback.
- Update the `sddm/Main.qml` line in `system/files/avgvr/SHA256SUMS`. The operator then runs `auspex system apply 060` with sudo. Step 060 does not change.

## 10. What the operator sees at login (answers brief question 4)

1. SDDM (AVGVR), with Hyprland preselected. The operator types the password.
2. Hyprland starts. The `hyprland.start` hook runs. In about 1 s: hyprpaper shows the AVGVR wallpaper, waybar shows on top, workspace 1 is active and empty.
3. The hook runs `notify-send -a auspex -t 4000 'Starting herdr' 'SUPER+/ shows all keys. SUPER+Return goes home.'` before it starts the desktop unit. mako shows it.
4. The herdr app maps on workspace 1, fills it, and takes focus. The empty time is the app start time (measure at build; expect 1 to 3 s).
5. If the herdr app does not map in 15 s, a oneshot `hl.timer` checks `hl.get_windows({ class = "herdr-app" })`. If it is empty, it shows `notify-send -u critical 'herdr did not start' 'Press SUPER+Return to try again. Logs: journalctl --user -u herdr-desktop'`.

There is no black screen: the wallpaper and waybar show from step 2.

## 11. Manifest

New rows in `manifest/user.tsv`, all `copy`, all `any`:

```
systemd/user/herdr-desktop.service                 ~/.config/systemd/user/herdr-desktop.service
config/hypr/keys.txt                               ~/.config/hypr/keys.txt
config/herdr-app/mods/auspex-keys/mod.json         ~/.config/herdr-app/mods/auspex-keys/mod.json
config/herdr-app/mods/auspex-keys/main.js          ~/.config/herdr-app/mods/auspex-keys/main.js
config/herdr-app/mods/auspex-keys/keys-data.js     ~/.config/herdr-app/mods/auspex-keys/keys-data.js
```

`auspex apply` does not run `systemctl --user daemon-reload`. The `hyprland.start` hook runs it before it starts the unit (4.3), so a changed unit file takes effect at the next login. To test a change in the same session, run `systemctl --user daemon-reload` by hand.

## 12. Invariants

- No file under `config/kde/` changes. `auspex check kde-untouched` passes.
- The desktop unit is never enabled and has no `[Install]`.
- No new package. No new resident process: fuzzel and notify-send are one-shot.
- Game rules (Steam, gamescope, Lutris, Heroic, battle.net) do not change. A game window opens on the active workspace (5.3).
- The SDDM theme still shows both sessions. No auto-login.

## 13. Tests

Bats tests that run without a display:

| Test | File |
|---|---|
| `hyprland.lua` starts `herdr-desktop.service` in the `hyprland.start` hook, and has no `[workspace 1 silent] herdr-app` line | `tests/hyprland.bats` (replaces the test at line ~190) |
| The SUPER+Return bind calls `herdr-desktop.service`, and does not run `jq` | `tests/hyprland.bats` (replaces the test at line ~195) |
| The herdr app window rule is still present | `tests/hyprland.bats` (unchanged) |
| A `workspace_rule` for workspace 1 sets `gaps_in = 0`, `gaps_out = 0`, `border_size = 0` | `tests/hyprland.bats` |
| `hyprland.shutdown` stops the desktop unit | `tests/hyprland.bats` |
| The SUPER+Q bind tests for class `herdr-app` | `tests/hyprland.bats` |
| The unit file has `Restart=always`, `StartLimitBurst`, the `ExecCondition` and no `[Install]` | `tests/hyprland.bats` or a new `tests/desktop-unit.bats` |
| Every `hl.bind(` line has a `-- key:` label | `tests/keys.bats` |
| `auspex keys render --print` equals the committed `keys.txt` and `keys-data.js` | `tests/keys.bats` |
| Adding a bind without a label makes `auspex keys render` fail | `tests/keys.bats` |
| `Main.qml` searches for `hyprland.desktop`, and `SHA256SUMS` matches | `tests/theme.bats` (or the existing SDDM test) |
| `auspex check hyprland-rules` prints FAIL when the workspace 1 rule is missing | `tests/hyprland.bats` |

`bin/auspex check --no-display` must pass.

Live tests (operator, in a Hyprland session):

1. `auspex apply`, then log out and log in. SDDM shows Hyprland preselected.
2. The wallpaper and the "Starting herdr" notification show, then the herdr app fills workspace 1 with no gap and no border.
3. SUPER+Q on the herdr app: the hint shows, the app stays.
4. Quit the herdr app from inside it: it comes back in about 1 s with the same spaces.
5. `kill -SEGV` the herdr app main process: it comes back. `journalctl --user -u herdr-desktop` shows the crash.
6. On workspace 1, open an app from SUPER+Space: it opens on workspace 1 and tiles next to the herdr app.
7. From workspace 2, SUPER+Return goes to the herdr app.
8. SUPER+/ shows the keys list. Escape closes it.
9. In the herdr app palette, "Show desktop keys" shows the same list.
10. Select Plasma at SDDM: Plasma starts, `systemctl --user is-active herdr-desktop` is `inactive`. At the next login, Hyprland is preselected.
11. SUPER+SHIFT+E: Hyprland exits, `herdr-desktop` is `inactive`.

## 14. Lock-out analysis

- If the desktop unit fails, the desktop still works: SUPER+Space opens apps, and SUPER+Return tries again.
- If Hyprland fails to start, SDDM comes back, and the operator selects Plasma. The KDE config is unchanged.
- If the new `Main.qml` fails to load, SDDM uses its built-in fallback theme. Step 060 undo restores the previous theme.
- The SUPER+Q guard affects only the herdr app. Every other window closes as today.

## 15. Not in this spec

- Auto-login (rejected by the operator).
- herdr app as a layer-shell background (rejected).
- uwsm or `graphical-session.target` integration.
- Moving the launcher key (T-1).

## 16. Items to verify at build

1. A failed `ExecCondition` does not trigger `Restart=always` (4.2).
2. `herdr-app ls` shows the same spaces after a unit restart (4.5).
3. The workspace 1 window rule does not pull the view on a restart (5.2).
4. The `HL.Workspace` name field, and a Lua dispatcher that moves a window by address (5.3).
5. The Lua form that runs a dispatcher inside a bind function (6.1).
6. The key name `slash` (8.3).
7. The `mod.json` `palette` format, mod relative imports, and a mod tab in a layout (8.4).
8. `model.file` in the SDDM session model (9.3).

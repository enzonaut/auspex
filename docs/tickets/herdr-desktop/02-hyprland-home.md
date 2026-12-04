# 02 Hyprland starts the desktop unit, home key and safe close

<!-- horch-ticket: 1 -->
**Persona:** primary `opus`
**Kind:** feature
**Review:** full
**Check:** `bats tests/hyprland.bats`
**Own:** `config/hypr/hyprland.lua`, `bin/auspex-check-hyprland-rules`, `tests/hyprland.bats`
**Do not touch:** `systemd/user/`, `manifest/user.tsv`, `config/hypr/agent-binds.lua`, `config/agent-keys.conf`, `config/herdr-app/`, `themes/`, `system/`, `config/kde/`, `/usr/share/plasma/`, `/etc/sddm.conf.d/`, `~/.config/kdeglobals`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

Hyprland starts the herdr app only through `herdr-desktop.service`, stops it at exit, tells the operator at login, and protects it from SUPER+Q. SUPER+Return goes home to it from any workspace.

## CONTEXT

- Spec: `docs/specs/herdr-desktop.md` sections 4.3, 6.1, 6.2, 7, 10 and 12.
- Decisions to apply (from `ai_docs/plans/herdr-desktop/decisions.md`):
  - The operator approved the spec on 2026-12-03.
  - The orchestrator applies after merge. Workers do not run `auspex apply`.
- `hyprland.start` hook (sections 4.3 and 10), in this order:
  1. Line 23 becomes `dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE`.
  2. `notify-send -a auspex -t 4000 'Starting herdr' 'SUPER+/ shows all keys. SUPER+Return goes home.'`
  3. `systemctl --user daemon-reload; systemctl --user reset-failed herdr-desktop.service; systemctl --user start herdr-desktop.service`. This replaces line 32 `[workspace 1 silent] herdr-app`.
  4. A oneshot `hl.timer` of 15 s. When `hl.get_windows({ class = "herdr-app" })` is empty, it runs `notify-send -u critical 'herdr did not start' 'Press SUPER+Return to try again. Logs: journalctl --user -u herdr-desktop'`.
- `hyprland.shutdown` hook: `systemctl --user stop herdr-desktop.service`.
- SUPER+SHIFT+E (line 47): a Lua function that runs the stop command, then `hl.dsp.exit()`.
- SUPER+Return (line 35, section 7): copy the Lua function of section 7. It focuses workspace 1. When no herdr-app window exists, it runs `reset-failed` and `start` on the unit. Remove the `hyprctl clients -j | jq` command. It never starts a second `herdr-app` outside the unit.
- SUPER+Q (line 37, section 6.1): copy the Lua function of section 6.1. On class `herdr-app` it shows the hint `notify-send -a auspex -t 2500 'herdr stays open' 'Close a tab inside herdr. SUPER+/ shows all keys.'` and does not close.
- Keep the herdr-app window rule at line 74 unchanged (section 5.2).
- Do not add the `-- key:` labels or the SUPER+/ bind. Ticket 04 adds them. Do not add the workspace 1 rule or the window hooks. Ticket 03 adds them.
- **Verify at build** (section 16 item 5): the Lua form that runs a dispatcher inside a bind function (`hl.dispatch(...)` or a call of the dispatcher value). Read the Hyprland Lua stubs on this machine. Use the form that `bin/auspex check hyprland` (Hyprland `--verify-config`) accepts.
- **Verify at build** (section 16 item 2): `herdr-app ls` shows the same spaces after a unit restart. Do not test it. Write it in the report as an operator item for ticket 08.

## PRIOR WORK

Ticket 01 added `systemd/user/herdr-desktop.service` and its manifest row. The orchestrator adds the 01 summary here.

## STEPS

1. Change the `hyprland.start` hook and add the `hyprland.shutdown` hook and the 15 s timer. Check: `grep -c 'herdr-desktop.service' config/hypr/hyprland.lua` is 3 or more, and `grep -F '[workspace 1 silent] herdr-app' config/hypr/hyprland.lua` finds nothing.
2. Change SUPER+Return, SUPER+Q and SUPER+SHIFT+E. Check: `grep -c jq config/hypr/hyprland.lua` is 0, and `bin/auspex check hyprland` passes (or prints skip when Hyprland is not installed).
3. Extend `bin/auspex-check-hyprland-rules`: FAIL when the start hook does not start `herdr-desktop.service`, or the shutdown hook does not stop it. Check: `bin/auspex check hyprland-rules` passes.
4. Update `tests/hyprland.bats` (section 13): replace the test at line 190 with 2 tests (the start hook starts the unit and has no `[workspace 1 silent] herdr-app`; SUPER+Return calls `herdr-desktop.service` and has no `jq`). Add tests: the shutdown hook stops the unit; SUPER+Q tests for class `herdr-app`; the herdr-app window rule is still present; `check hyprland-rules` fails when the start hook line is missing. Check: `bats tests/hyprland.bats` passes.

## Operator steps

Do not run `auspex apply`, `hyprctl reload` or `systemctl --user`. The orchestrator applies after merge. Ticket 08 puts the live tests 2, 3, 4, 5, 7 and 11 of spec section 13 in the checklist.

## CONSTRAINTS

- Warning: do not run `auspex apply`, `systemctl --user`, `hyprctl dispatch` or sudo. No test starts `herdr-app` or `notify-send`.
- Do not change any `hl.window_rule` line or any game rule.
- Keep all existing bats tests green. Keep `shellcheck` clean.

## DONE WHEN

- `bats tests/hyprland.bats`, `bin/auspex check hyprland-rules`, `bin/auspex check hyprland`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own** (plus files that `auspex check skill --fix` generates).

## REPORT

- `horch ledger progress` after steps 1, 2 and 4.
- The `horch ledger done` summary names the dispatcher form that you used (verify item 5) and whether `bin/auspex check hyprland` ran `--verify-config` or printed skip.

# 06 Display and window commands

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** feature
**Review:** full
**Check:** `bats tests/desktop-hypr.bats` and `bin/auspex check --no-display`
**Own:** `lib/desktop-hypr.sh` (new), `bin/auspex-display-list`, `bin/auspex-window-list`, `bin/auspex-window-focus`, `bin/auspex-window-move` (all new), `tests/desktop-hypr.bats` (new), `tests/fixtures/desktop/hypr*` (new), `agent/skills/auspex/reference/commands.md` (generated only)
**Do not touch:** `lib/desktop.sh`, `lib/desktop-*.sh` of other groups, `lib/common.sh`, `lib/heal.sh`, `bin/` (except the 4 new files), `claude/`, `agent/` (except the generated `commands.md`), `tests/desktop-unit.bats`, `tests/` (except `tests/desktop-hypr.bats` and the `hypr*` fixtures), `config/`, `system/`, `hooks/`, `systemd/`, `themes/`, `config/kde/`, `~/.config/`, `~/.claude/`, `~/.local/state/auspex/`, `manifest/`, `docs/specs/`

## GOAL

`auspex display list` lists the monitors. `auspex window list` lists the mapped windows. `auspex window focus` and `auspex window move` act on 1 window that a selector names. All 4 are Hyprland only, exit 4 on KDE, have text and `--json` output, and have bats tests with fakes. `lib/desktop-hypr.sh` holds the selector, and ticket 08 uses it.

## CONTEXT

- Spec: `docs/specs/agentic-desktop.md` sections 5 (5.5 session check), 6.1 (rows 10 to 13), 6.5, 6.6, 6.7 and 13.1 (`tests/desktop-hypr.bats` row).
- Decisions: `ai_docs/plans/agentic-desktop/decisions.md`. Question 4: use `dispatch`; if it is not available, use `hyprctl eval` with the `hl.dsp` form and record it. Question 6: no `kscreen-doctor`; `display list` exits 4 on KDE.
- Prior work: ticket 03 adds `lib/desktop.sh` with `desktop_hypr`, `desktop_hyprctl`, `desktop_tool`, `desktop_json_or_text` and the exit codes. Every `hyprctl` call goes through `desktop_hyprctl` (it adds `-i <sig>`). Do not change `lib/desktop.sh`. If a shared rule is wrong, send QUESTION.
- Tickets 04, 05 and 07 run at the same time as this ticket. Follow the commands.md conflict rule in `MAP.md`.
- Headers: spec 6.1 rows 10 to 13. `display list` and `window list` are `effect=read`, `level=1`. `window focus` and `window move` are `effect=change`, `level=2`, `prompt=true`.
- Put these in `lib/desktop-hypr.sh`: the read of mapped clients, the monitor name of each window, the window object of row 11, and the selector of 6.7 (`address:`, `class:`, `title:`, `pid:`, bare text). Give the selector a function that ticket 08 can call: it returns 1 window object, or exits 5 and prints the candidates. The command never passes the selector text to `hyprctl`. It passes only the address.
- `display list`: `MODE` is `<width>x<height>@<refresh to 2 decimals>`, or `disabled`. `window list`: titles are cut to 60 characters in text only.
- `window focus` exits 1 if `dispatch` does not print `ok`. `window move` takes a whole number workspace 1 or more, else exit 2. Its JSON is the window after the move (read `clients` again).
- Tests (13.1): monitors text and JSON; KDE gives exit 4 and the message names KDE Plasma; no instance gives exit 4; `instances -j` with a dead pid gives exit 4; `window list` marks the focused window; each selector form; `window focus firefox` calls `dispatch focuswindow address:0x...`; `window move firefox 4` calls `movetoworkspacesilent 4,address:0x...`; `window move firefox x` exits 2; 2 matches exit 5. The `instances -j` fake uses the pid `$$`.
- **Verify at build** (17, 6.6): run `hyprctl -j clients` and confirm the keys `mapped`, `hidden`, `address`, `workspace.name` and `monitor`. Make the fixtures match the real form. Then run 1 time each, with the current state only: `hyprctl dispatch focuswindow address:<address of the window that has focus now>`, and `hyprctl dispatch movetoworkspacesilent <its current workspace>,address:<same address>`. Confirm the output `ok` with the 0.57 Lua config. If `dispatch` is not available, use the `hl.dsp` form and record it.
- **Live tests** (13.2): `auspex display list` and `auspex window list`, with and without `--json`. Then `auspex window focus address:<focused window>` and `auspex window move address:<focused window> <its current workspace>`, 1 time each. Confirm the focus and the workspace did not change.

## STEPS

1. Write `lib/desktop-hypr.sh` and the `hypr*` fixtures (do the `clients` key check first). Check: `shellcheck lib/desktop-hypr.sh` is clean.
2. Write the 4 commands and `tests/desktop-hypr.bats`. Check: `bats tests/desktop-hypr.bats` passes.
3. Run `bin/auspex check skill --fix`. Check: `bin/auspex commands --check`, `bin/auspex check permissions` and `bin/auspex check --no-display` pass.
4. Do the `dispatch` check and the live tests. Check: the focused window and its workspace are the same as before.

## CONSTRAINTS

- Never run sudo, `auspex apply` or `auspex undo`.
- No live `hyprctl dispatch` other than the 2 same-state calls above, and the 2 same-state live command runs.
- Never pass selector text to `hyprctl`.
- All JSON comes from `jq`.
- Do not change `lib/desktop.sh`. Do not touch `tests/desktop-unit.bats`.
- No new package. No KDE change.
- Keep all existing bats tests green and `shellcheck` clean.

## DONE WHEN

- `bats tests/desktop-hypr.bats` and `bin/auspex check --no-display` pass.
- The `dispatch` check and the live tests ran, and the desktop state is the same as before.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after steps 2 and 4.
- The `horch ledger done` summary gives the `dispatch` form that works (`dispatch` or `hl.dsp`), the `clients` key check result, the name of the selector function for ticket 08, and the test count.

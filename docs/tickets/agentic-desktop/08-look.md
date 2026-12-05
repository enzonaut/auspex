# 08 auspex look

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** feature
**Review:** full
**Check:** `bats tests/look.bats` and `bin/auspex check --no-display`
**Own:** `bin/auspex-look` (new), `tests/look.bats` (new), `tests/fixtures/look/` (new), `agent/skills/auspex/reference/commands.md` (generated only)
**Do not touch:** `lib/` (read and source `lib/desktop.sh` and `lib/desktop-hypr.sh`, do not change them), `bin/` (except `bin/auspex-look`), `claude/`, `agent/` (except the generated `commands.md`), `tests/fixtures/desktop/` (read only), `tests/` (except `tests/look.bats` and `tests/fixtures/look/`), `config/`, `system/`, `hooks/`, `systemd/`, `themes/`, `config/kde/`, `~/.config/`, `~/.claude/`, `~/.local/state/auspex/`, `manifest/`, `docs/specs/`

## GOAL

`auspex look` writes a PNG of the focused monitor, all monitors, the active window or 1 named visible window, and prints its absolute path. The agent opens the path with its Read tool. The long side of the image is 2048 px or less. Old files are cleaned at each run. Hyprland only.

## CONTEXT

- Spec: `docs/specs/agentic-desktop.md` sections 5, 6.1 (row 15), 6.7, 9 (9.1 to 9.3), 12 (order 3) and 13.1 (`tests/look.bats` row).
- Decisions: `ai_docs/plans/agentic-desktop/decisions.md`. Question 1: `auspex look` runs with no prompt in `auspex agent` sessions. Ticket 02 already added `Bash(auspex look*)` and `Read(~/.cache/auspex/look/**)` to allow.
- Prior work: ticket 03 adds `lib/desktop.sh` (`desktop_hypr`, `desktop_hyprctl`, `desktop_tool` with `AUSPEX_GRIM`). Ticket 06 adds `lib/desktop-hypr.sh` with the selector function (6.7) and the window object. Source both. Do not change them. If a helper is missing, put it in `bin/auspex-look`. If a shared rule is wrong, send QUESTION.
- Header: spec 6.1 row 15. `effect=read`, `level=1`, no `prompt`.
- Targets (default `screen`): `screen` = `grim -o <focused monitor>`; `all` = `grim` with no `-o`; `active` = `grim -g "<x>,<y> <w>x<h>"` from `activewindow` `at` and `size`; `<selector>` = 1 window per 6.7 that is on the active workspace of a monitor, else exit 5 with `window '<text>' is not visible (workspace <n>)`. Do not switch workspaces. A region capture says `region capture` in text and `"region":true` in JSON.
- Size: `grim -s <factor>`. Factor = min(monitor `scale`, 2048 / long side of the logical size). Window logical size = `size`. Monitor logical size = `width` / `scale` by `height` / `scale`. For 5120×2160 at scale 1 the factor is 0.4.
- Folder: `$AUSPEX_LOOK_DIR`, default `$HOME/.cache/auspex/look` (not `XDG_CACHE_HOME`). Mode 0700; set it again if it is different. File: `look-<UTC %Y%m%dT%H%M%SZ>-<n>.png`, `<n>` from 1 up to a free name, mode 0600 (`umask 077`).
- Cleanup at the start of each run: delete `look-*.png` older than 15 minutes (`find -mmin +15`), then keep only the 20 newest `look-*.png`. Delete no other file. Do not follow links.
- JSON keys: `path`, `target`, `monitor`, `width`, `height`, `region`. `width` and `height` are the computed values. Text: 1 line, the absolute path.
- Fixtures: put `look` fixtures in `tests/fixtures/look/`. You may read the `hypr*` fixtures of ticket 06 in `tests/fixtures/desktop/`, but do not change them. The `grim` fake writes the 8-byte PNG signature to its last argument and logs its arguments.
- Tests (13.1): `screen` calls `grim -o DP-1 -s <factor>`; `active` calls `grim -g` with the `activewindow` geometry; a selector on a hidden workspace exits 5; file mode 0600 and folder mode 0700; cleanup with 25 old files and 3 new files made with `touch -d` leaves only the 20 newest and none older than 15 minutes; a link in the folder is not followed; the factor for 5120×2160 at scale 1 is 0.4; KDE exits 4; `AUSPEX_GRIM=/nonexistent` exits 3 and names grim.
- **Verify at build** (17, 9.1): run `hyprctl -j monitors all` and read `scale` of each monitor. Run `auspex look` and read the PNG size (for example with `file`). Confirm the long side is 2048 px or less and that it matches the computed `width` and `height`.
- **Live tests** (13.2): `auspex look` and `auspex look active`, with and without `--json`. Open each PNG with the Read tool and confirm it shows the screen or the window. Confirm the folder mode is 0700 and the file mode is 0600.

## STEPS

1. Write `bin/auspex-look` and the `look` fixtures. Check: `shellcheck bin/auspex-look` is clean.
2. Write `tests/look.bats`. Check: `bats tests/look.bats` passes.
3. Run `bin/auspex check skill --fix`. Check: `bin/auspex commands --check`, `bin/auspex check permissions` and `bin/auspex check --no-display` pass.
4. Do the verify-at-build step and the live tests. Check: the PNG size matches, and the modes are 0700 and 0600.

## CONSTRAINTS

- Never run sudo, `auspex apply` or `auspex undo`.
- No `hyprctl dispatch`. The command does not switch workspaces or change focus.
- Do not use `slurp` or `grim -T`.
- Never copy a look file into the repo. Never commit a PNG from a live run.
- All JSON comes from `jq`.
- Do not change `lib/desktop.sh` or `lib/desktop-hypr.sh`.
- No new package. No KDE change.
- Keep all existing bats tests green and `shellcheck` clean.

## DONE WHEN

- `bats tests/look.bats` and `bin/auspex check --no-display` pass.
- The live tests ran, and each PNG shows the screen or the window.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after steps 2 and 4.
- The `horch ledger done` summary gives the monitor scale, the live PNG size for `screen` and `active`, the folder and file modes, and the test count.

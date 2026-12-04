# 11 auspex check heal

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** feature
**Review:** light
**Check:** `bats tests/heal-check.bats`
**Own:** `bin/auspex-check-heal`, `tests/heal-check.bats`, `agent/skills/auspex/reference/commands.md` (generated only), `claude/agent-settings.json` (1 allow rule only, if needed)
**Do not touch:** `lib/heal.sh`, `bin/auspex-heal`, `bin/auspex-agent`, `bin/auspex-check`, `tests/heal.bats`, `tests/heal-units.bats`, `tests/heal-hooks.bats`, `tests/heal-lua.bats`, `tests/heal-agent.bats`, `hooks/`, `systemd/`, `manifest/`, `claude/deny.json`, `claude/heal-settings.json`, `claude/headless-settings.json`, `config/`, `system/`, `themes/`, `config/kde/`, `~/.config/`, `~/.local/state/auspex/`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

`bin/auspex check` runs `bin/auspex-check-heal`. It verifies the heal units, the timer values, the heal settings deny list and the Lua hook position, and it runs all the heal bats files. It exits 77 when a tool it needs is missing.

Requirement: none of its own. It makes the static checks of R4, R6 and R9 part of every `auspex check`.

## CONTEXT

- Spec: `docs/specs/self-heal.md` section 17.1. If the spec is missing, send BLOCKED.
- Copy the form of `bin/auspex-check-timer` and `bin/auspex-check-claude-settings`: the header lines (`# auspex:summary=`, `# auspex:args=none`, `# auspex:level=1`, `# auspex:requires-sudo=false`), `source lib/common.sh`, and `exit 77` with a message when `bats` or `systemd-analyze` is missing. `bin/auspex-check` runs every `bin/auspex-check-*`, so the new file needs no other wiring. Confirm this in `bin/auspex-check`.
- The checks:
  - `systemd-analyze --user verify` on temp copies of `auspex-heal.service`, `auspex-heal.timer`, `auspex-heal-kick@.service`, `herdr-desktop.service` and `auspex-update-check.service`, with `%h/.local/bin/auspex` replaced by `$AUSPEX/bin/auspex` (as `tests/heal-units.bats` of ticket 03 does).
  - The timer has `OnUnitActiveSec=30min` and `WantedBy=timers.target`.
  - `claude/heal-settings.json` denies `Bash(sudo*)`, `Bash(auspex system apply*)`, `Bash(auspex system undo*)` and `git push` (a short static subset of the ticket 06 tests).
  - In `config/hypr/hyprland.lua`, the `hl.on("config.reloaded"` line is above the first `dofile(`.
  - It runs `bats` on `tests/heal.bats`, `tests/heal-units.bats`, `tests/heal-hooks.bats`, `tests/heal-lua.bats` and `tests/heal-agent.bats`.
- Permissions: a level 1 command needs an allow rule in `claude/agent-settings.json`. **Verify at build:** `Bash(auspex check*)` likely covers `auspex check heal` already. Run `bin/auspex check permissions`. Add a rule only if it fails, and say so in the report.
- Generated skill file: run `bin/auspex check skill --fix` and commit `commands.md`. Do not edit it by hand.
- `tests/heal-check.bats` is a new file. It runs `bin/auspex-check-heal` once on the repo (pass), once with a temp copy of `hyprland.lua` where the hook is below the first `dofile` (fail), and once with `bats` removed from a temp PATH (exit 77). Give the script a way to read a temp repo dir (it reads `$AUSPEX`, so set `AUSPEX` to a temp copy).

## PRIOR WORK

Tickets 03, 05, 06 and 10 added the units, the Lua hook, the heal settings and the last heal bats tests. The orchestrator adds their summaries here.

## STEPS

1. Write `bin/auspex-check-heal`. Check: `shellcheck bin/auspex-check-heal` is clean and `bin/auspex check heal` passes.
2. Run `bin/auspex check permissions` and `bin/auspex check skill --fix`. Check: `bin/auspex check permissions` and `bin/auspex check skill` pass.
3. Write `tests/heal-check.bats`. Check: `bats tests/heal-check.bats` passes, and `bin/auspex check --no-display` lists `heal` as passed.

## CONSTRAINTS

- Warning: do not run `auspex apply`, `auspex undo`, `systemctl --user` (start, enable, restart or daemon-reload), `hyprctl dispatch`, a real `claude` or `auspex-agent` session, or sudo. `systemd-analyze --user verify` on temp copies is read-only and is allowed.
- The check is read-only. It writes only to a temp dir.
- No new package. No new resident process. No KDE change.
- Keep all existing bats tests green. Keep `shellcheck` clean.

## DONE WHEN

- `bats tests/heal-check.bats`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after steps 1 and 3.
- The `horch ledger done` summary gives the permissions verify result and the run time of `bin/auspex check heal`.

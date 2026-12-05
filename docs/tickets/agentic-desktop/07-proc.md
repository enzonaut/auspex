# 07 Process command

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** feature
**Review:** full
**Check:** `bats tests/desktop-proc.bats` and `bin/auspex check --no-display`
**Own:** `lib/desktop-proc.sh` (new), `bin/auspex-proc-top` (new), `tests/desktop-proc.bats` (new), `tests/fixtures/desktop/proc-a/`, `tests/fixtures/desktop/proc-b/` (new), `agent/skills/auspex/reference/commands.md` (generated only)
**Do not touch:** `lib/desktop.sh`, `lib/desktop-*.sh` of other groups, `lib/common.sh`, `lib/heal.sh`, `bin/` (except `bin/auspex-proc-top`), `claude/`, `agent/` (except the generated `commands.md`), `tests/` (except `tests/desktop-proc.bats` and the 2 proc fixture trees), `config/`, `system/`, `hooks/`, `systemd/`, `themes/`, `config/kde/`, `~/.config/`, `~/.claude/`, `~/.local/state/auspex/`, `manifest/`, `docs/specs/`

## GOAL

`auspex proc top` lists the processes that use the most RAM or CPU, from `/proc`, with text and `--json` output. CPU % comes from 2 reads of `stat`, not from `ps`. It has bats tests with fixture trees.

## CONTEXT

- Spec: `docs/specs/agentic-desktop.md` sections 5, 6.1 (row 14), 6.8 and 13.1 (`tests/desktop-proc.bats` row).
- Prior work: ticket 03 adds `lib/desktop.sh` with `desktop_tool` (for `jq`), `desktop_json_or_text` and the exit codes. Do not change `lib/desktop.sh`. If a shared rule is wrong, send QUESTION.
- Tickets 04, 05 and 06 run at the same time as this ticket. Follow the commands.md conflict rule in `MAP.md`.
- Header: spec 6.1 row 14. `effect=read`, `level=1`, no `prompt`.
- Options: `--by ram|cpu` (default `ram`), `--count <n>` (default 10, 1 to 50). A bad option exits 2.
- Reads `$AUSPEX_PROC` (default `/proc`): `<pid>/comm`, `<pid>/status` (`Uid`, `VmRSS`), `<pid>/stat` (fields 14 and 15). The `comm` field in `stat` can hold spaces and `)`: split after the last `)`.
- CPU: 2 reads, `AUSPEX_PROC_INTERVAL` seconds apart (default 1). The second read uses `$AUSPEX_PROC_AFTER` (default `$AUSPEX_PROC`). CPU % = delta ticks / (`getconf CLK_TCK` × interval) × 100. With `AUSPEX_PROC_NOSLEEP=1` the command does not sleep but uses the interval in the formula.
- RAM: `VmRSS` in MiB. Skip a process with no `VmRSS` (a kernel thread). Skip a process that ends between the reads. User: `getent passwd <uid>`, or the uid.
- No external tool other than `getconf`, `getent` and `jq`.
- Tests (13.1): `--by ram` sorts by `VmRSS`; `--by cpu` uses the `proc-a` and `proc-b` deltas; a pid missing from `proc-b` is skipped; a kernel thread is skipped; `--count 3` gives 3 rows; `--count 0` exits 2; JSON has the keys `by`, `interval`, `processes`.
- **Live tests** (13.2): `auspex proc top --by cpu`, with and without `--json`. It exits 0.

## STEPS

1. Write `lib/desktop-proc.sh`, `bin/auspex-proc-top` and the 2 fixture trees. Check: `shellcheck` is clean.
2. Write `tests/desktop-proc.bats`. Check: `bats tests/desktop-proc.bats` passes.
3. Run `bin/auspex check skill --fix`. Check: `bin/auspex commands --check`, `bin/auspex check permissions` and `bin/auspex check --no-display` pass.
4. Run the live tests. Check: each exits 0 within 3 seconds.

## CONSTRAINTS

- Never run sudo, `auspex apply` or `auspex undo`.
- Do not send a signal to any process. Read only.
- Do not use `ps %cpu`.
- All JSON comes from `jq`.
- Do not change `lib/desktop.sh`.
- No new package. No KDE change.
- Keep all existing bats tests green and `shellcheck` clean.

## DONE WHEN

- `bats tests/desktop-proc.bats` and `bin/auspex check --no-display` pass.
- The live tests ran and exited 0.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after steps 2 and 4.
- The `horch ledger done` summary gives the live run time and the test count.

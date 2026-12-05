# 09 Request map and skill

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** feature
**Review:** full
**Check:** `bats tests/requests.bats` and `bin/auspex check --no-display`
**Own:** `agent/skills/auspex/reference/requests.md` (new), `agent/skills/auspex/SKILL.md`, `tests/requests.bats` (new)
**Do not touch:** `agent/skills/auspex/reference/` (except `requests.md`), `agent/skills/auspex/reference/commands.md`, `bin/`, `lib/`, `claude/`, `tests/` (except `tests/requests.bats`), `config/`, `system/`, `hooks/`, `systemd/`, `themes/`, `config/kde/`, `~/.config/`, `~/.claude/`, `~/.local/state/auspex/`, `manifest/`, `docs/specs/`

## GOAL

`reference/requests.md` maps plain requests to 1 command or 1 repo file. `SKILL.md` points to it and has a short "Desktop actions" section. A bats test checks that each answer is a real command name or a real path, and that each desktop command has a row.

## CONTEXT

- Spec: `docs/specs/agentic-desktop.md` sections 8 (8.1 to 8.3), 12 (order 4) and 13.1 (`tests/requests.bats` row).
- Prior work: tickets 03 to 08 add the 15 desktop commands. Ticket 01 adds `auspex commands --json`. Read `auspex commands --json` to get the real names.
- `requests.md` form (8.1): the title `# Requests`, the 2-line intro of the spec, then 1 table with 2 columns `Request` and `Answer`. 25 rows or more. Include the 27-row minimum set of 8.1. Each Answer cell has exactly 1 backticked span: an `auspex ...` command name with no arguments, or a repo path. No `<` or `>` in a span. At least 1 row for each of the 15 desktop commands. At least 5 rows map to a repo file or an existing command.
- `tests/requests.bats` (8.2): counts the table rows (lines that start with `| ` after the separator line) and fails under 25; extracts the Answer span of each row and fails if there is not exactly 1; an `auspex ...` span must equal a `name` from `auspex commands --json` (`jq -r '.[].name'`); any other span must be a path that exists in the repo; each desktop command name (group in `audio net bt display window proc look`) is in 1 row or more.
- `SKILL.md` (8.3): add `requests.md` to the Reference table with the text of 8.3. Add a section "Desktop actions" of 8 lines or fewer with the 4 points of 8.3. `SKILL.md` has 81 non-empty lines now. It must stay at 150 lines or fewer (`auspex check skill`).
- Do not name `AUSPEX_BT_TIMEOUT` or `AUSPEX_PROC_NOSLEEP` in the skill (13.1).
- **Verify at build** (17, 8.1): read the `summary` of `heal` and `keys` in `auspex commands --json`. Confirm that `auspex heal` answers "Is the desktop healthy?" (row 24) and `auspex keys` answers "Add a hotkey" (row 26). If a summary does not fit, use the command or file that does, and write the change in the report.

## STEPS

1. Do the rows 24 and 26 check. Write `reference/requests.md`. Check: each `auspex` span is in `bin/auspex commands --json`.
2. Write `tests/requests.bats`. Check: `bats tests/requests.bats` passes.
3. Change `SKILL.md`. Check: `bin/auspex check skill` passes and `SKILL.md` has 150 lines or fewer.
4. Check: `bin/auspex check --no-display` passes.

## CONSTRAINTS

- Never run sudo, `auspex apply` or `auspex undo`.
- Do not edit `commands.md`. This ticket adds no command, so `commands.md` does not change.
- No new package. No KDE change.
- Keep all existing bats tests green.

## DONE WHEN

- `bats tests/requests.bats` and `bin/auspex check --no-display` pass.
- `requests.md` has 25 rows or more, and each of the 15 desktop commands has a row.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after steps 2 and 3.
- The `horch ledger done` summary gives the row count, the result of the rows 24 and 26 check, the `SKILL.md` line count, and the test count.

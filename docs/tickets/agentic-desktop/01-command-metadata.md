# 01 Command metadata and auspex commands --json

<!-- horch-ticket: 1 -->
**Persona:** primary `opus`
**Kind:** feature
**Review:** full
**Check:** `bats tests/commands.bats` and `bin/auspex check --no-display`
**Own:** `bin/auspex-commands`, the header comment lines of every existing `bin/auspex-*` file (comment lines only), `lib/common.sh` (new function `auspex_header_all` only), `tests/commands.bats`, `tests/fixtures/commands/` (new), `agent/skills/auspex/reference/commands.md` (generated only)
**Do not touch:** the code lines (not the header comments) of `bin/auspex-*`, `bin/auspex`, `lib/` (except `auspex_header_all` in `lib/common.sh`), `claude/`, `agent/` (except the generated `commands.md`), `tests/` (except `tests/commands.bats` and `tests/fixtures/commands/`), `config/`, `system/`, `hooks/`, `systemd/`, `themes/`, `config/kde/`, `~/.config/`, `~/.claude/`, `~/.local/state/auspex/`, `manifest/`, `docs/specs/`

## GOAL

Every `bin/auspex-*` command has the headers `effect` and `example` (spec 4.1). `auspex commands --check` checks them. `auspex commands --json` prints 1 JSON array with the 11 keys of spec 4.4. `auspex commands --markdown` has an `Effect` column. The agent can find every command, its effect and an example from 1 call.

## CONTEXT

- Spec: `docs/specs/agentic-desktop.md` sections 2, 4 (4.1 to 4.5), 12 (order 1) and 13.1 (`tests/commands.bats` row).
- Decisions: `ai_docs/plans/agentic-desktop/decisions.md`. No existing command gets `prompt=true`.
- New headers go after `# auspex:requires-sudo=` in the top comment block (4.1). `effect` is `read` or `change`. 1 `example` or more, each one starts with `auspex <words of this command>`. `prompt=true` only with `effect=change`.
- `auspex_header` in `lib/common.sh` returns the first match only. Add `auspex_header_all <file> <key>`: it prints every value of the key, 1 per line, in file order. It uses the same scan as `auspex_header` (skip the shebang, stop at the first line that is not a comment).
- Effect values (4.2): read = `commands`, `facts`, `legio`, `plan`, `status`, `check`, every `check-*` except `check-skill`, `system-plan`. Change = `agent`, `apply`, `check-skill`, `heal`, `keys`, `migrate`, `system-apply`, `system-prepare`, `system-undo`, `theme-build`, `undo`, `update-check`.
- The spec says 35 existing files. The base branch has 34 `bin/auspex-*` files (`bin/auspex` is the router and is not one of them). Use the real count. The test compares to `ls bin/auspex-* | wc -l`, not to a fixed number.
- `--check` rules (4.3): fail when `effect` is missing or has another value; when no `example` exists; when an `example` does not start with `auspex <words>` of the same command; when `prompt` is not `true`, or `prompt=true` is on a `read` command. `HEADERS=(summary args level requires-sudo)` is at line 10 of `bin/auspex-commands`.
- `--json` (4.4): `name` is the output of `auspex_command_words`; `group` is the first word of `name`; `level` is a number; `sudo` and `prompt` are booleans (`prompt` is `false` when the header is missing). Build each item with `jq -n --arg ...` and join with `jq -s 'sort_by(.name)'`. No JSON from `printf`. No `jq`: print `jq is missing; run step 030-auspex-tools` to stderr and exit 3. The modes are exclusive: `--json` with another option exits 2.
- `--markdown` (4.5): new column `Effect` after `Level`. A prompt command shows `change (prompt)`.
- **Verify at build** (17, 4.2): read each existing `bin/auspex-*` file and confirm its effect. Where a command has a read mode and a change mode, the value is `change`. If a file does not agree with the 4.2 table, use the value that the code shows and write the difference in the report.

## STEPS

1. Add `auspex_header_all` to `lib/common.sh`. Check: a bats test reads 2 `example` lines from a fixture file in file order.
2. Add `effect` and 1 or more `example` lines to the header of each existing `bin/auspex-*` file (verify each effect, as CONTEXT says). Change only comment lines. Check: `git diff` shows only `# auspex:` lines in `bin/`.
3. Change `bin/auspex-commands`: `--check` rules, `--json`, the `--markdown` Effect column. Check: `bin/auspex commands --check` passes, and `bin/auspex commands --json | jq length` equals the count of `bin/auspex-*` files.
4. Write `tests/commands.bats` and the fixture commands in `tests/fixtures/commands/` (13.1): `--json` is a valid array; its length equals the count of `bin/auspex-*`; every item has the 11 keys; `effect` is `read` or `change`; `examples` is not empty; `--check` fails on a fixture command with no `effect`, with no `example`, with an example of another command, and with `prompt=true` on a read command; `--json` with no `jq` exits 3; `--json --markdown` exits 2. Check: `bats tests/commands.bats` passes.
5. Run `bin/auspex check skill --fix` and commit the regenerated `commands.md`. Check: `bin/auspex check --no-display` passes.

## CONSTRAINTS

- Never run sudo, `auspex apply` or `auspex undo`.
- Change no code line of an existing `bin/auspex-*` file. Only the header comment block.
- Do not edit `commands.md` by hand.
- No new package. No KDE change.
- Keep all existing bats tests green and `shellcheck` clean.

## DONE WHEN

- `bats tests/commands.bats` and `bin/auspex check --no-display` pass.
- `bin/auspex commands --json` prints 1 item per `bin/auspex-*` file, each with the 11 keys.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after steps 2, 3 and 5.
- The `horch ledger done` summary gives the count of commands, the effect of each command where it is different from the 4.2 table (or "all agree"), and the test count.

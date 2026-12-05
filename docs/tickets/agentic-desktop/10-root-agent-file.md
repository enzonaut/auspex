# 10 Root agent file

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** docs
**Review:** light
**Check:** `bats tests/agent-file.bats` and `bin/auspex check --no-display`
**Own:** `CLAUDE.md` (new, repo root), `tests/agent-file.bats` (new)
**Do not touch:** `AGENTS.md`, `agent/`, `bin/`, `lib/`, `claude/`, `tests/` (except `tests/agent-file.bats`), `config/`, `system/`, `hooks/`, `systemd/`, `themes/`, `config/kde/`, `~/.config/`, `~/.claude/`, `~/.local/state/auspex/`, `manifest/`, `docs/specs/`

## GOAL

A short `CLAUDE.md` in the repo root tells an agent that starts in the repo where to begin: `auspex commands --json`, the skill, and the request map. It does not conflict with a fleet worker's ticket. A bats test keeps each command and path in it real.

## CONTEXT

- Spec: `docs/specs/agentic-desktop.md` sections 10 (10.1, 10.2), 12 (order 5) and 13.1 (`tests/agent-file.bats` row).
- Decisions: `ai_docs/plans/agentic-desktop/decisions.md`. Question 2: the file is `CLAUDE.md`, not `AGENTS.md`.
- Prior work: ticket 01 adds `auspex commands --json`. Ticket 09 adds `agent/skills/auspex/reference/requests.md`. The base has no `CLAUDE.md` and no `AGENTS.md` in the root.
- Outline (10.1), 60 lines or fewer: title and 1 line; "Start here" (3 lines); "Everyday actions" (4 lines); "Changes" (5 lines); "Tests" (2 lines); "Layout" (5 lines or fewer). Use the text of 10.1.
- The file names only commands and paths that exist. It does not repeat the command list. Fleet workers load this file, so it gives no order that a ticket can conflict with (for example, no rule about branches, commits or which files to edit).
- `tests/agent-file.bats` (10.2): the file exists and has 60 lines or fewer; each backticked `auspex ...` span, without `--` options and with `|` alternatives expanded to 1 group per word, equals a `name` in `auspex commands --json` or a group of 1 or more commands; each backticked repo path exists; the word `sudo` appears only in the sentence "never run sudo".

## STEPS

1. Write `CLAUDE.md`. Check: `wc -l CLAUDE.md` is 60 or fewer.
2. Write `tests/agent-file.bats`. Check: `bats tests/agent-file.bats` passes.
3. Check: `bin/auspex check --no-display` passes.

## CONSTRAINTS

- Never run sudo, `auspex apply` or `auspex undo`.
- Do not create `AGENTS.md`.
- No new package. No KDE change.
- Keep all existing bats tests green.

## DONE WHEN

- `bats tests/agent-file.bats` and `bin/auspex check --no-display` pass.
- `CLAUDE.md` has 60 lines or fewer.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after step 2.
- The `horch ledger done` summary gives the `CLAUDE.md` line count and the test count.

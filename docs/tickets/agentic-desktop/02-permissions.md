# 02 Permissions for desktop commands

<!-- horch-ticket: 1 -->
**Persona:** primary `opus`
**Kind:** feature
**Review:** full
**Check:** `bats tests/check-permissions.bats` and `bin/auspex check --no-display`
**Own:** `claude/agent-settings.json`, `bin/auspex-check-permissions`, `tests/check-permissions.bats` (new), `agent/skills/auspex/reference/permissions.md`
**Do not touch:** `claude/deny.json`, `claude/headless-settings.json`, `claude/heal-settings.json`, `bin/` (except `bin/auspex-check-permissions`), `lib/`, `agent/` (except `reference/permissions.md`), `tests/` (except `tests/check-permissions.bats`), `config/`, `system/`, `hooks/`, `systemd/`, `themes/`, `config/kde/`, `~/.config/`, `~/.claude/`, `~/.local/state/auspex/`, `manifest/`, `docs/specs/`

## GOAL

`claude/agent-settings.json` has 1 exact allow rule for each desktop read command and a new `permissions.ask` array with 1 rule for each desktop change command. `auspex check permissions` fails when a prompt command has no ask rule, or has an allow rule, or when a read command has an ask rule. This lands before the desktop commands, so `auspex check permissions` passes at each later merge.

## CONTEXT

- Spec: `docs/specs/agentic-desktop.md` sections 7 (7.1 to 7.5), 12 (order 2a) and 13.1 (`tests/check-permissions.bats` row).
- Decisions: `ai_docs/plans/agentic-desktop/decisions.md`. Question 1: `auspex look` is allowed with no prompt in `auspex agent` sessions only. Question 5: no desktop command goes in `headless-settings.json` or `heal-settings.json`. Question 9: this ticket lands before the P2 tickets.
- Prior work: ticket 01 adds the `effect`, `example` and `prompt` headers and `auspex_header_all`. Read `prompt` and `effect` with `auspex_header`.
- The exact allow lines (7.2), after the existing `auspex` rules: `Bash(auspex audio list*)`, `Bash(auspex net state*)`, `Bash(auspex net wifi*)`, `Bash(auspex bt list*)`, `Bash(auspex display list*)`, `Bash(auspex window list*)`, `Bash(auspex proc top*)`, `Bash(auspex look*)`, `Read(~/.cache/auspex/look/**)`.
- The new `permissions.ask` array (7.2): `Bash(auspex audio output*)`, `Bash(auspex audio volume*)`, `Bash(auspex audio mute*)`, `Bash(auspex bt connect*)`, `Bash(auspex bt disconnect*)`, `Bash(auspex window focus*)`, `Bash(auspex window move*)`.
- No group-wide rule (7.1). `Bash(auspex audio*)` would allow `auspex audio volume` too, because a `*` rule is a prefix.
- The desktop commands do not exist yet. A rule for a missing command is harmless (spec 12). Confirm that no existing allow rule is a prefix of a new command name.
- `bin/auspex-check-permissions` changes (7.3): read `permissions.ask` into an array `ask`. A level 1 or 2 command with no `prompt=true`: no change. A command with `prompt=true`: fail if no `ask` rule matches it (`prompt command '<cmd>' has no ask rule in claude/agent-settings.json`); fail if an `allow` rule covers it (`prompt command '<cmd>' has an allow rule in claude/agent-settings.json`); fail if the live `~/.claude/settings.json` allow list covers it. A command with `effect=read`: fail if an `ask` rule matches it. Use the existing `matches` and `allows` functions.
- `reference/permissions.md` changes: see 7.4 (level 2 row text, the 4 examples, "Where the rules live", "What to do at each level").
- **Verify at build** (17, 7.5): the live `ask` prompt test needs `auspex audio volume`, which ticket 03 adds. Ticket 03 runs it. This ticket records only the static check.

## STEPS

1. Add the allow lines and the `ask` array to `claude/agent-settings.json`. Change nothing else in the file. Check: `jq . claude/agent-settings.json` is valid.
2. Change `bin/auspex-check-permissions` per 7.3. Check: `bin/auspex check permissions` passes on the repo.
3. Write `tests/check-permissions.bats` with fixture repos from `make_repo_copy`: a prompt command with an ask rule and no allow rule passes; a prompt command covered by `Bash(auspex audio*)` in allow fails; a prompt command with no ask rule fails; a read command with an ask rule fails. Use a temp `HOME` with a fake `~/.claude/settings.json`. Check: `bats tests/check-permissions.bats` passes.
4. Change `reference/permissions.md` per 7.4. Check: `bin/auspex check --no-display` passes.

## CONSTRAINTS

- Never run sudo, `auspex apply` or `auspex undo`.
- Do not change the live `~/.claude/settings.json`. Tests use a temp `HOME`.
- Do not change `claude/deny.json`, `claude/headless-settings.json` or `claude/heal-settings.json`.
- No new package. No KDE change.
- Keep all existing bats tests green and `shellcheck` clean.

## DONE WHEN

- `bats tests/check-permissions.bats` and `bin/auspex check --no-display` pass.
- `claude/agent-settings.json` has the 9 new allow lines and the 7 ask lines of spec 7.2, and no other change.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after steps 2 and 3.
- The `horch ledger done` summary lists the new allow and ask rules and the new check messages.

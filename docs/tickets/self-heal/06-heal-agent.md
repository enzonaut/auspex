# 06 Heal agent mode, settings and prompt

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** security
**Review:** full
**Check:** `bats tests/heal-agent.bats`
**Own:** `bin/auspex-agent` (the `--heal` mode only), `claude/heal-settings.json`, `agent/heal-prompt.md`, `manifest/user.tsv` (1 row), `claude/deny.json` (2 rules), `agent/skills/auspex/reference/commands.md` (generated only), `agent/skills/auspex/reference/targets.md` (generated only), `tests/heal-agent.bats`
**Do not touch:** `lib/heal.sh`, `bin/auspex-heal`, `tests/heal.bats`, `tests/agent.bats`, `claude/agent-settings.json`, `claude/headless-settings.json`, `lib/common.sh`, `lib/system-steps.sh`, `hooks/`, `systemd/`, `config/`, `system/`, `themes/`, `config/kde/`, `~/.config/`, `~/.claude/`, `~/.local/state/auspex/`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

`auspex-agent --heal --prompt-file <input.md> --report <report.md>` runs a headless `claude -p` session with the heal settings file. The session can edit and commit user-tier config in `~/repos/auspex` and run `auspex apply`. It cannot edit the code that apply runs, cannot run sudo and cannot push. `--headless` does not change.

Requirement: R9 (the heal agent repairs user-tier files only, through `auspex apply`, and never runs sudo). Tickets 07 and 09 add the R9 run tests (repo busy, hand edit, missing drift, commit).

## CONTEXT

- Spec: `docs/specs/self-heal.md` sections 9.1, 9.2, 9.3, 9.4 (last line), 15, 18 and Open questions 2 and 9. If the spec is missing, send BLOCKED.
- Read `bin/auspex-agent` first. The `--headless` mode builds `claude -p --settings "$HOME/.config/auspex/claude/headless-settings.json" --disallowedTools "Edit,Write,NotebookEdit" "$prompt"`. Add `--heal` as a 4th mode in the same style:
  - `--heal` needs `--prompt-file <file>` and `--report <file>`. Add `--prompt-file` as a new option. Keep the "use only 1 of ..." error and add `--heal` to it.
  - The prompt is the text of `$AUSPEX/agent/heal-prompt.md`, a blank line, then the text of the prompt file.
  - The command is `claude -p --settings "$HOME/.config/auspex/claude/heal-settings.json" "<prompt>"`, with no `--disallowedTools`.
  - It runs in `$HOME/repos/auspex` (the same repo dir that the other modes use; copy how they find it), with `AUSPEX_ACTOR=agent` and `AUSPEX_HEAL_RUN` from the caller (`auspex heal run` sets it). If `AUSPEX_HEAL_RUN` is not set, `--heal` sets it to a new run id.
  - The output goes to the report file, as in `--headless`.
  - `--dry-run` prints the command line, the env (`AUSPEX_ACTOR=agent`, `AUSPEX_HEAL_RUN=...`) and the cwd, and runs nothing.
- Change the header lines: `# auspex:summary=` names the heal mode, and `# auspex:args=` adds `--heal --prompt-file <file>`. Keep `# auspex:level=3`. Then run `bin/auspex check skill --fix` and commit the result. Do not edit `commands.md` by hand.
- `claude/heal-settings.json`: the allow and deny lists of section 9.2, word for word. Read `claude/headless-settings.json` and `claude/agent-settings.json` for the JSON layout and for how `~` paths are written in `Edit(...)` and `Write(...)` rules. Use the same form.
- **Verify at build** (9.2, Open question 9): replace `Bash(systemctl --user restart *)` with 1 allow rule per auspex unit of the probe unit list (ticket 01, `lib/heal.sh`), for example `Bash(systemctl --user restart herdr-desktop.service)`. Before you do, confirm from the Claude Code docs or a test fixture that the matcher treats a rule with no `*` as an exact match. If it does not, keep `restart *`, rely on the deny list, and write why in the report.
- Manifest row (15), session `any`, mode `copy`: `claude/heal-settings.json` → `~/.config/auspex/claude/heal-settings.json`. Then add its 2 rules (`Edit(<target>)`, `Write(<target>)`) to `claude/deny.json`, as `bin/auspex check permissions --print` prints them, and run `bin/auspex check skill --fix` for `targets.md`. Ticket 03 also adds rows and rules; if the files conflict, keep both sets.
- `agent/heal-prompt.md`: the fixed text of section 9.3, in Simplified Technical English. It must end with the instruction for the 2 last output lines: `RESULT: fixed|not-fixed|system|hand-edit` and `CHANGED: <file list or none>`. It needs no manifest row: `bin/auspex-agent` reads it from the repo. It is not under `agent/skills/`, so the skill tree does not deploy it.
- Open question 2: `--headless` keeps `--disallowedTools` and `headless-settings.json`. Add a test that proves that.
- `lib/system-steps.sh` already refuses `auspex system apply` and `undo` when `AUSPEX_ACTOR=agent` (line near 280). Do not change it. Add a test that runs `bin/auspex system apply x` with `AUSPEX_ACTOR=agent` and sees the refusal, with no sudo call (fake `sudo` on PATH that logs).
- Tests: `tests/heal-agent.bats` is a new file. Use `tests/test_helper.bash`. Read the JSON with `jq`. Do not change `tests/agent.bats`; it must stay green.

## PRIOR WORK

Ticket 01 added `lib/heal.sh` (the unit list) and `bin/auspex-heal`. Ticket 03 added 3 manifest rows and 6 deny rules. The orchestrator adds their summaries here.

## STEPS

1. Write `claude/heal-settings.json` and `agent/heal-prompt.md`. Check: `jq . claude/heal-settings.json` passes.
2. Add `--heal` and `--prompt-file` to `bin/auspex-agent`, and change its header. Check: `shellcheck bin/auspex-agent` is clean, and `bats tests/agent.bats` passes.
3. Add the manifest row and the 2 deny rules, and run `bin/auspex check skill --fix`. Check: `bin/auspex check permissions` and `bin/auspex check skill` pass.
4. Write `tests/heal-agent.bats`. Check: `bats tests/heal-agent.bats` passes with these tests:
   - `--heal --dry-run` prints a `claude -p --settings .../heal-settings.json` line, with no `--disallowedTools`, with `AUSPEX_ACTOR=agent` and `AUSPEX_HEAL_RUN`, and with the cwd `~/repos/auspex`.
   - The dry-run prompt starts with the text of `agent/heal-prompt.md` and holds the text of the prompt file.
   - `--heal` with no `--prompt-file` or no `--report` exits non-zero. `--heal --headless` exits non-zero.
   - `--headless --dry-run` still has `--disallowedTools "Edit,Write,NotebookEdit"` and `headless-settings.json`.
   - `heal-settings.json` denies `Bash(sudo*)`, `Bash(auspex system apply*)`, `Bash(auspex system undo*)`, the `--force` and `--adopt` forms, `git push`, `add -A`, `add .`, `add --all`, `commit -a`, `--amend`, `reset`, `checkout`, `revert`, and `hyprctl` `dispatch`, `keyword` and `eval`.
   - Every `Edit(...)` and `Write(...)` allow rule is under `~/repos/auspex/`. `Edit` and `Write` are denied on `system/**`, `packages/**`, `~/.config/**`, `claude/**`, `hooks/**`, `bin/**`, `lib/**`, `agent/**`, `.claude/**` and `systemd/user/auspex-heal*`.
   - No `hyprctl` allow rule is `Bash(hyprctl -i *)` or another form with no subcommand. The only `hyprctl` subcommands allowed are `configerrors`, `reload` and `instances`.
   - The git commit allow rule is `Bash(git -C ~/repos/auspex commit -m "heal *)` only.
   - `AUSPEX_ACTOR=agent bin/auspex system apply x` is refused and the fake `sudo` log is empty.

## CONSTRAINTS

- Warning: do not run `auspex apply`, `auspex undo`, `systemctl --user` (start, enable, restart or daemon-reload), `hyprctl dispatch`, a real `claude` or `auspex-agent` session (only `--dry-run`), or sudo. Do not copy `heal-settings.json` to `~/.config/auspex/claude/`.
- Do not widen `claude/agent-settings.json`, `claude/headless-settings.json` or the operator's `~/.claude/settings.json`.
- No new package. No new resident process. No KDE change.
- Keep `tests/agent.bats` and all other bats tests green. Keep `shellcheck` clean.

## DONE WHEN

- `bats tests/heal-agent.bats`, `bats tests/agent.bats`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after steps 2, 3 and 4.
- The `horch ledger done` summary gives the result of the restart-rule verify item (Open question 9): per-unit rules or `restart *`, and why.

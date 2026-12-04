# 10 System tier, notifications, status and reports

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** feature
**Review:** light
**Check:** `bats tests/heal.bats`
**Own:** `lib/heal.sh`, `bin/auspex-heal`, `tests/heal.bats`, `tests/fixtures/heal/`
**Do not touch:** `bin/auspex-agent`, `bin/auspex-system-prepare`, `bin/auspex-apply`, `bin/auspex-undo`, `lib/common.sh`, `lib/system-steps.sh`, `hooks/`, `systemd/`, `manifest/`, `claude/`, `agent/`, `config/`, `system/`, `themes/`, `config/kde/`, `~/.config/`, `~/.local/state/auspex/`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

A system-step fault gets a prepared step and a notification, and no agent. Every outcome sends the exact text and urgency of section 12.1. `auspex heal status` and `auspex heal log` show the state and the reports. Old run dirs are removed.

Requirements: R10 (system tier: prepare and notify), R13 (notifications), R14 (reports, status and log).

## CONTEXT

- Spec: `docs/specs/self-heal.md` sections 9.4, 12.1 and 12.2. If the spec is missing, send BLOCKED.
- System tier (9.4): for a `system-step` fault, run `"$AUSPEX/bin/auspex" system prepare <step>`, notify, and set the state `system`. No agent attempt until the probe no longer finds the fault. Read `bin/auspex-system-prepare` for its args. The tests use a stub prepare that logs its args.
- Notifications (12.1): change the notify function of ticket 07 so it sends these 8 texts, with `--app-name=auspex`. `<what broke>` is at most 80 characters (cut it).

  | Outcome | Urgency | Text |
  |---|---|---|
  | cheap remedy | low | `auspex fixed: <what broke>. <what it did>.` |
  | agent fixed | normal | `auspex fixed: <what broke>. Changed: <files> (commit heal <fault id>). Undo: auspex undo` |
  | not fixed, undone | critical | `auspex could not fix: <what broke>. Its change is undone and reverted. Report: auspex heal log` |
  | not fixed, not undone | critical | `auspex could not fix: <what broke>. Not undone: you changed the repo during the attempt. Report: auspex heal log` |
  | given up | critical | `auspex stopped trying: <what broke>. Report: auspex heal log` |
  | system | critical | `auspex: system step <step> needs you. Run: auspex system apply <step>` |
  | hand edit | normal | `auspex: <file> differs from the last apply (hand edit?). Not changed. Report: auspex heal log` |
  | repo busy | normal | `auspex found: <what broke>. Not fixed: the repo has uncommitted changes. Commit them, then auspex heal run` |

- When `notify-send` fails or is missing, write the same text to the journal (`logger -t auspex-heal` or `systemd-cat -t auspex-heal`; pick the one the repo already uses, and stub it in the tests).
- Layout (12.2) under `$AUSPEX_STATE/heal/`: `lock`, `off`, `triggers`, `heal.log` (time, run id, fault id, step, outcome), `agent-starts`, `faults/<id>.json`, and `<run ts>/` with `triggers`, `probe-before.txt`, `report.md`, and `<fault id>/{input.md, agent.md, agent.patch, probe-after.txt}`. Confirm that tickets 07 to 09 wrote this layout, and fix only the gaps.
- A run with no fault writes 1 `heal.log` line and no run dir.
- Each run removes run dirs older than 30 days (use `AUSPEX_HEAL_NOW` and the dir name, not the file time).
- `report.md`: the faults, the steps, the outcome, the changed files and the `RESULT:` and `CHANGED:` lines of the agent.
- `auspex heal status`: on or off (with the reason from `heal/off`), the next run of `auspex-heal.timer` (from `systemctl --user list-timers auspex-heal.timer`, a read-only call; print `unknown` when it fails), the open faults with state and attempt count, and the last 5 outcomes from `heal.log`.
- `auspex heal log [<n>]`: print the `report.md` of the newest run, or of the run `<n>` back.

## PRIOR WORK

Ticket 09 added the fixed check and the undo. The orchestrator adds its summary here.

## STEPS

1. Add the system-tier path. Check: the R10 test passes: a stub `auspex-check-system-steps` fail calls the stub prepare once, calls no agent, sends the system text, and sets the state `system`; a 2nd run with the same fault calls neither.
2. Change the notify function to the 8 texts and add the journal fallback. Check: 1 test per outcome compares the stub `notify-send` log with the text and urgency of the table; with a `notify-send` stub that exits 1, the text goes to the stub journal command.
3. Add the cleanup, `report.md`, `status` and `log`. Check: `bats tests/heal.bats` passes with these tests: `status` lists 1 open fault after a failed run; `log` prints the fault id; a run with no fault adds 1 `heal.log` line and no dir; a run dir 31 days old is removed and a run dir 29 days old stays.

## CONSTRAINTS

- Warning: do not run `auspex apply`, `auspex undo`, `auspex system apply`, `auspex system prepare` (only the stub), `systemctl --user` (start, enable, restart or daemon-reload), `hyprctl dispatch`, a real `claude` or `auspex-agent` session, or sudo.
- No new package. No new resident process. No KDE change.
- Keep all existing bats tests green. Keep `shellcheck` clean.

## DONE WHEN

- `bats tests/heal.bats`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after steps 1 and 3.
- The `horch ledger done` summary names the journal command used for the fallback.

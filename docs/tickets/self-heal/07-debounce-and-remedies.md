# 07 Debounce, cheap remedies and the first agent call

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** feature
**Review:** full
**Check:** `bats tests/heal.bats`
**Own:** `lib/heal.sh`, `bin/auspex-heal`, `tests/heal.bats`, `tests/fixtures/heal/`
**Do not touch:** `bin/auspex-agent`, `bin/auspex-apply`, `bin/auspex-undo`, `lib/common.sh`, `lib/system-steps.sh`, `hooks/`, `systemd/`, `manifest/`, `claude/`, `agent/`, `config/`, `system/`, `themes/`, `tests/heal-agent.bats`, `config/kde/`, `~/.config/`, `~/.local/state/auspex/`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

`auspex heal run` waits for the debounce, probes again, tries the cheap remedy for each fault class, and only then calls the heal agent through `auspex-agent --heal` with a written `input.md`. A dirty repo stops the agent. A hand edit is only reported.

Requirement: R7 (debounce and cheap remedy before the agent). This ticket also adds the R9 run tests for repo busy, hand edit and missing drift, and changes the R2 tests to count agent calls.

## CONTEXT

- Spec: `docs/specs/self-heal.md` sections 4.5, 6, 7 (7.1, 7.2, 7.3), 9.1 and Open question 8. If the spec is missing, send BLOCKED.
- Ticket 02 wrote the run frame: the lock, the trigger read and the dedup. Add the steps of this ticket inside that frame. Do not change the lock or the kick.
- Debounce (7.1): wait `AUSPEX_HEAL_DEBOUNCE` seconds (default 10), then probe again. A fault that is gone gets 1 `transient` line in `heal/heal.log` and no notification. The tests set `AUSPEX_HEAL_DEBOUNCE=0`.
- Cheap remedies (7.2):
  - `hypr-config`: `hyprctl -i <sig> reload`, wait 2 s, probe again. At most 1 reload per fault id per 24 h. Record the reload time in `heal/faults/<id>.json` (Open question 8). Use `AUSPEX_HEAL_NOW` for the time, so the tests can move the clock.
  - `unit-failed`: `systemctl --user reset-failed <unit>`, then `systemctl --user restart <unit>`, wait 5 s, probe again. Only once per unit per 24 h, recorded in the same way.
  - `apply-drift`, kind `hand-edit`: no agent. Notify once and set the state `hand-edit` in the fault json. A second run with the same fault sends no new notification.
  - `apply-drift`, kind `missing`: no cheap remedy. Go to the agent.
  - `system-step`: no cheap remedy. Ticket 10 adds the system-tier path. Until then, record the fault and do not call the agent.
  - A fault that a cheap remedy clears gets a low notification and a report line, and no agent.
- Wait times: put the 2 s and 5 s waits behind 1 variable, so the tests can set them to 0. Name it in `lib/heal.sh` and in the test `setup`.
- Repo busy (7.3): before the agent, run `git -C "$AUSPEX" status --porcelain -- manifest/user.tsv <paths>`, the same check as `auspex_git_check` in `lib/common.sh`. Read that function; call it or copy its git command, but do not change `lib/common.sh`. Any output means: no agent, a `repo busy` notification, a `heal.log` line, and no attempt counted.
- Agent call (9.1): `timeout 15m "$AUSPEX/bin/auspex-agent" --heal --prompt-file <input.md> --report <agent.md>`, with `AUSPEX_HEAL_RUN` set to the run id. The tests use the stub `auspex-agent` in `tests/fixtures/heal/bin`. Ticket 06 adds `--heal` to the real `bin/auspex-agent`; do not change it here.
- `input.md` (4.5): the fault (class, subject, id, full probe output), the triggers, the last 3 generations (number, kind, actor, reason, targets from `meta.json`), `git status --short`, `git log --oneline -5`, for `hypr-config` the error and the 20 lines around it, for `unit-failed` the `systemctl --user status <unit>` output and its journal lines, and the earlier attempts from the fault json. It holds no env values, no secrets and no file outside `~/repos/auspex`, `~/.config` and `~/.local/state/auspex`.
- **Path mismatch in the spec:** section 4.5 says `heal/<run ts>-<fault id>/input.md`, and section 12.2 says `heal/<run ts>/<fault id>/input.md`. Use 12.2. Write this choice in the report.
- Notifications: ticket 10 writes the 8 final texts. In this ticket, send through 1 function in `lib/heal.sh` (`notify-send --app-name=auspex -u <urgency> ...`), with the 12.1 texts for the 4 outcomes of this ticket (cheap remedy, hand edit, repo busy, and the agent outcome as a plain line). Ticket 10 changes only that function and its texts.
- Tests: add to `tests/heal.bats`, with the stubs of ticket 01. The stub `auspex-agent` logs 1 line per call, so a test counts agent calls by the line count.

## PRIOR WORK

Ticket 01 added the probes and stubs. Ticket 02 added the kick, the lock and the dedup. Ticket 06 added `auspex-agent --heal`. The orchestrator adds their summaries here.

## STEPS

1. Add the debounce and the cheap remedies. Check: the R7 accept tests pass: an error, then `[""]` gives no reload, no agent and 1 `transient` line; an error that clears after the reload gives 1 reload, no agent and 1 low notification; an error that never clears gives 1 agent call.
2. Add the 24 h limit for the reload and the restart. Check: a test with `AUSPEX_HEAL_NOW` sees 1 reload in 2 runs 1 h apart, and 2 reloads in 2 runs 25 h apart.
3. Add `input.md`, the repo busy check and the agent call. Check: a test reads `input.md` and finds the fault id, the triggers and the `git log` lines, and finds no line from a test env value (set `SECRET_TEST=xyz` and grep for `xyz`); with a dirty `manifest/user.tsv` in a temp repo, the agent stub is not called and 1 `repo busy` notification is sent.
4. Add the hand-edit and missing drift paths, and change the R2 tests. Check: `bats tests/heal.bats` passes with these tests: hand edit gives no agent and 1 notification over 2 runs; missing drift gives 1 agent call; 3 runs in a row with the same fault give 1 agent call; 4 trigger lines for 1 fault give 1 agent call and 1 report.

## CONSTRAINTS

- Warning: do not run `auspex apply`, `auspex undo`, `systemctl --user` (start, enable, restart or daemon-reload), `hyprctl reload`, `hyprctl dispatch`, a real `claude` or `auspex-agent` session, or sudo. The tests run the remedies only against the stubs.
- Tests use a temp `HOME`, `AUSPEX_STATE` and a temp git repo for `AUSPEX` when they need git. No test reads the real `~/repos/auspex` state.
- No new package. No new resident process. No KDE change.
- Keep all existing bats tests green. Keep `shellcheck` clean.

## DONE WHEN

- `bats tests/heal.bats`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after steps 1, 3 and 4.
- The `horch ledger done` summary names the `input.md` path choice (12.2) and the name of the wait-time variable.

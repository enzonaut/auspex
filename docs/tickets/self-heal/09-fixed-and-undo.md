# 09 Fixed check and failed-fix undo

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** security
**Review:** full
**Check:** `bats tests/heal.bats`
**Own:** `lib/heal.sh`, `bin/auspex-heal`, `tests/heal.bats`, `tests/fixtures/heal/`
**Do not touch:** `bin/auspex-agent`, `bin/auspex-apply`, `bin/auspex-undo`, `lib/common.sh`, `lib/system-steps.sh`, `hooks/`, `systemd/`, `manifest/`, `claude/`, `agent/`, `config/`, `system/`, `themes/`, `config/kde/`, `~/.config/`, `~/.local/state/auspex/`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

After the agent, the run probes again and decides "fixed" by itself. When the fault is not fixed, the run undoes the agent generations, saves the agent diff, reverts the agent commits and drops its uncommitted changes. It never undoes or reverts work that the operator did during the attempt.

Requirements: R11 (fixed means the probe runs again), R12 (failed fix: undo). This ticket also adds the R9 commit test.

## CONTEXT

- Spec: `docs/specs/self-heal.md` sections 10, 11, 18 and Open questions 3 and 7. If the spec is missing, send BLOCKED.
- Fixed (10): wait 10 s (the same wait variable as ticket 07, 0 in tests), then probe again. Fixed means the fault id is gone and there is no new fault of the same class. The run does not trust the `RESULT:` line of the agent. Write the result to `<run ts>/<fault id>/probe-after.txt` and to the fault json.
- Open question 7: run `bin/auspex check --no-display` before and after the agent and record the time of each in `heal.log`. In the tests, put a stub `auspex-check` result in place (an env variable that names the check command is enough), so the bats run does not start the full check.
- Before the agent, read and keep: the latest generation number (as `lib/common.sh` reads it) and `git -C "$AUSPEX" rev-parse HEAD`.
- Failed fix (11), in this order:
  1. Save `<run ts>/<fault id>/agent.patch`: `git diff <HEAD before> HEAD` plus the uncommitted changes (`git diff HEAD`).
  2. When the attempt made generations with actor `agent` and reason `heal <fault id>` (read `meta.json`), run `"$AUSPEX/bin/auspex" undo --to <gen before>`.
  3. Run `git revert --no-edit` on each commit after `<HEAD before>` whose subject starts with `heal <fault id>`, newest first.
  4. Drop the uncommitted agent changes (`git checkout -- <paths>` and remove new files, only for paths that the agent changed).
- Operator guard (11): when a generation with actor `operator`, or a commit whose subject does not start with `heal `, came after the "before" values, do no undo, no revert and no drop. The outcome is `not undone`.
- Revert conflict (11): run `git revert --abort` and the outcome is `not undone`.
- `auspex undo` and `git revert` run only inside the temp repo and temp state of the tests. The stub agent makes its change by writing a file, running `git commit -m "heal <id>"`, and running the real `bin/auspex apply` with `AUSPEX_ACTOR=agent` in the temp sandbox (copy how `tests/apply.bats` sets up the sandbox).
- Commit test (R9): after a stub agent run that fixes the fault, `git log -1 --format=%s` starts with `heal <fault id>`, the commit holds only the changed files, and the stub `git` push log is empty (no push call). Add a fake `git` wrapper on PATH that logs `push` and passes every other call to the real `git`.
- **Verify at build** (18, Open question 3): does `auspex apply` refuse or warn when a target was hand edited? Read `bin/auspex-apply` and `lib/common.sh`. Write the answer in the report. If apply overwrites a hand edit with no warning, say so: the hand-edit path of ticket 07 (no agent) is then the only guard.

## PRIOR WORK

Ticket 08 added the guard and the fault json. The orchestrator adds its summary here.

## STEPS

1. Add the probe after the agent and the check before and after. Check: the R11 tests pass: a stub that prints `RESULT: fixed` but leaves the fault gives `not-fixed`; a stub that clears the fault but adds a new `unit-failed` fault gives `not-fixed`; a stub that clears the fault gives `fixed`.
2. Add the patch save, the undo, the revert and the drop. Check: the R12 test in a temp git repo passes: the last generation has kind `undo`, `git log -1` is a revert, `git diff <HEAD before>` shows no change in the tree, and `agent.patch` holds the agent diff.
3. Add the operator guard and the revert abort. Check: with an operator commit made during the stub agent run, there is no undo and no revert and the outcome is `not undone`; with a forced revert conflict, `git status` is clean of a revert in progress and the outcome is `not undone`.
4. Add the commit test. Check: `bats tests/heal.bats` passes.

## CONSTRAINTS

- Warning: do not run `auspex apply`, `auspex undo`, `systemctl --user` (start, enable, restart or daemon-reload), `hyprctl dispatch`, a real `claude` or `auspex-agent` session, or sudo on this machine. `bin/auspex apply`, `bin/auspex undo` and `git revert` run only in the temp sandbox of a test.
- Do not run `git revert`, `git checkout` or `git reset` in the real repo or the worktree from a test.
- No new package. No new resident process. No KDE change.
- Keep all existing bats tests green. Keep `shellcheck` clean.

## DONE WHEN

- `bats tests/heal.bats`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after steps 1, 2 and 3.
- The `horch ledger done` summary gives the Open question 3 answer and the measured time of `bin/auspex check --no-display` on this machine (Open question 7).

# 02 Kick, run lock, off and on, KDE

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** feature
**Review:** full
**Check:** `bats tests/heal.bats`
**Own:** `lib/heal.sh`, `bin/auspex-heal`, `tests/heal.bats`, `tests/fixtures/heal/`
**Do not touch:** `bin/auspex-agent`, `bin/auspex-apply`, `bin/auspex-undo`, `lib/common.sh`, `lib/system-steps.sh`, `hooks/`, `systemd/`, `manifest/`, `claude/`, `agent/`, `config/`, `system/`, `themes/`, `config/kde/`, `~/.config/`, `~/.local/state/auspex/`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

Every trigger is a cheap kick. `auspex heal kick <trigger>` records the trigger and starts `auspex-heal.service` with `--no-block`. `auspex heal run` takes 1 lock for the whole machine, drains the triggers and runs the probes. `auspex heal off` and `auspex heal on` stop and start self-heal. Outside Hyprland, kick and run do nothing and exit 0.

Requirements: R2 (kick, 1 run at a time), R15 (off and on), R16 (KDE does nothing).

## CONTEXT

- Spec: `docs/specs/self-heal.md` sections 5 (the kick, 3 steps), 6, 8 (row "No recursion"), 12.2 (state dir), 13 and 14.
- Kick (5): exit 0 at once when `heal/off` exists, `AUSPEX_HEAL=0`, or the desktop is not Hyprland. Else append `<iso time>\t<trigger>` to `heal/triggers`, then `systemctl --user start --no-block auspex-heal.service`. A kick never probes, never waits and always exits 0, also when `systemctl` fails.
- No recursion (8): when `AUSPEX_HEAL_RUN` is set, the kick records the trigger but does not start the unit.
- Run, this ticket's part (6): take `heal/lock` with `flock -n` (held: exit 0). Wait for `$AUSPEX_STATE/lock` with `flock -w 60 -s`; if it is still held, exit 0. Move `heal/triggers` to `heal/<run ts>/triggers`. Write a `timer` trigger line when no new line is there (5.4). Run the probes. Write 1 `heal.log` line per run with no fault (no run dir). Remove run dirs older than 30 days. At the end, do at most 1 more pass when a new trigger line came that is not from the heal agent. Tickets 07 to 10 add the fault steps between the probes and the end.
- Drop own kicks (6 item 4): this ticket adds the hook point. Ticket 08 fills it, because 08 records the generation number before and after the agent.
- Not Hyprland (14): `XDG_CURRENT_DESKTOP` does not contain `Hyprland`, or `hyprctl instances -j` gives an empty list or only stale entries (ticket 01). Print "not Hyprland". Write 1 `heal.log` line at most once per day for this case.
- Off (13): `auspex heal off [--reason <text>]` creates `heal/off` with the time and the reason. `auspex heal on` removes it. With `heal/off`, kick and run print "self-heal is off" and exit 0. `auspex heal check` still works.
- **Verify at build** (6, Open question 6): after the shared `flock -w 60 -s` on `$AUSPEX_STATE/lock` succeeds, the run releases that lock at once. It holds it neither during the probes nor during the agent. Add a bats test: a stub agent runs `bin/auspex apply` in the temp `HOME` during a run, and apply does not stop with "another apply or undo holds".

## PRIOR WORK

Ticket 01 wrote `lib/heal.sh`, `bin/auspex-heal check`, the stubs and `tests/heal.bats`. The orchestrator adds its summary here.

## STEPS

1. Add `kick`, `off` and `on`. Check: bats tests pass: kick appends 1 trigger line and calls `systemctl --user start --no-block auspex-heal.service`; kick exits 0 when the stub `systemctl` fails; `kick unit-failed:herdr-desktop.service` adds 1 `unit-failed:herdr-desktop.service` line (R5 accept, the unit side is ticket 03); with `AUSPEX_HEAL_RUN` set, kick records the line and makes no `systemctl` call.
2. Add `run` with the 2 locks, the drain and the probes. Check: 3 `auspex heal run` at the same time with a stub agent that sleeps 2 s give 1 probe pass with a fault (count the probe calls in the stub log; ticket 07 changes this test to count agent calls).
3. Add the off, `AUSPEX_HEAL=0` and KDE tests. Check: after `off`, kick makes no `systemctl` call and run makes no probe call; after `on`, both work; `AUSPEX_HEAL=0 auspex heal kick x` makes no call; with `XDG_CURRENT_DESKTOP=KDE`, run calls no `hyprctl`, `systemctl`, `notify-send` or agent and exits 0.
4. Add the lock release test. Check: `bats tests/heal.bats` passes.

## CONSTRAINTS

- Warning: do not run `auspex apply`, `auspex undo`, `systemctl --user` (start, enable, restart or daemon-reload), `hyprctl dispatch`, a real `claude` or `auspex-agent` session, or sudo. Do not run `auspex heal kick` or `auspex heal run` with the real `~/.local/state/auspex`.
- Tests may run `bin/auspex apply` only inside `auspex_test_setup` (temp `HOME` and `AUSPEX_STATE`), as `tests/apply.bats` does.
- No new package. No new resident process. No KDE change.
- Keep all existing bats tests green. Keep `shellcheck` clean.

## DONE WHEN

- `bats tests/heal.bats`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after steps 1, 2 and 4.
- The `horch ledger done` summary gives the result of the lock release verify item.

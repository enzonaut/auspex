# 08 Loop guard

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** feature
**Review:** full
**Check:** `bats tests/heal.bats`
**Own:** `lib/heal.sh`, `bin/auspex-heal`, `tests/heal.bats`, `tests/fixtures/heal/`
**Do not touch:** `bin/auspex-agent`, `bin/auspex-apply`, `bin/auspex-undo`, `lib/common.sh`, `lib/system-steps.sh`, `hooks/`, `systemd/`, `manifest/`, `claude/`, `agent/`, `config/`, `system/`, `themes/`, `config/kde/`, `~/.config/`, `~/.local/state/auspex/`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

The heal run can never loop. It starts at most 1 agent per run, waits 30 min between attempts on 1 fault, stops after 2 attempts in 24 h, starts at most 6 agents per day, and ignores the kicks that its own agent made.

Requirement: R8 (loop guard).

## CONTEXT

- Spec: `docs/specs/self-heal.md` sections 6 (items 3, 4 and 5), 8 and Open question 5. If the spec is missing, send BLOCKED.
- Add the guard in `lib/heal.sh`, before the agent call of ticket 07. Use `AUSPEX_HEAL_NOW` for every time compare.
- The rules (8):
  - 1 agent per run. The run takes the first fault that passes the guard. It lists the other open faults under "also seen" in `input.md` and in the report.
  - Cooldown: no agent for a fault id less than 30 min after its last attempt.
  - 2 attempts per fault id in 24 h. After that the state is `given-up`. Notify `given-up` at most once per 24 h per fault id.
  - Daily cap: at most `HEAL_MAX_AGENT_STARTS_PER_DAY` (6) agent starts in 24 h, recorded 1 line per start in `heal/agent-starts`. Put the constant at the top of `lib/heal.sh` with a comment (Open question 5).
  - The agent call keeps `timeout 15m` (ticket 07).
  - `AUSPEX_HEAL_RUN` set in the env: `auspex heal run` exits 0 at once and calls no agent (no recursion).
  - A fault that was `fixed` and comes back within 24 h counts as a failed attempt.
- Fault json (6, item 5): `heal/faults/<id>.json` holds `first_seen`, `last_seen`, `attempts` (a list of `{time, run, outcome}`) and `state` (`open`, `fixed`, `given-up` or `system`, plus `hand-edit` from ticket 07). Write it with `jq` to a temp file and `mv`, as `auspex_meta_write` in `lib/common.sh` does.
- Own kicks (6, item 4): the run reads the generation number before and after the agent. It drops each `apply:<n>` and `undo:<n>` trigger line where `<n>` is a generation that this run made.
- Extra pass (6, item 3): before exit, the run reads `heal/triggers` again. When a new line is there that is not from its own agent, it does at most 1 more pass. Never a 2nd extra pass.

## PRIOR WORK

Ticket 07 added the debounce, the remedies, `input.md` and the agent call. The orchestrator adds its summary here.

## STEPS

1. Add the fault json read and write, the cooldown and the 2-attempt limit. Check: the R8 fake-clock test passes: with a fault that never clears, a run at t=0 min calls the agent, t=10 does not, t=40 does, t=80 sets `given-up` and sends 1 notification, t=90 sends no notification.
2. Add the daily cap and "also seen". Check: with 7 faults over 7 runs in 1 day, the 7th fault gets no agent call, and `heal/agent-starts` has 6 lines; a run with 2 faults calls the agent once and `input.md` names the 2nd fault under "also seen".
3. Add the own-kick drop, the recursion stop, the fixed-comes-back rule and the extra pass. Check: `bats tests/heal.bats` passes with these tests: an `apply:<n>` line for a generation the stub agent made does not cause a 2nd pass; a new `hypr-reload` line written during the run causes exactly 1 more pass; with `AUSPEX_HEAL_RUN=x`, `auspex heal run` calls no agent; a fault marked `fixed` at t=0 that comes back at t=60 has 1 failed attempt in its json.

## CONSTRAINTS

- Warning: do not run `auspex apply`, `auspex undo`, `systemctl --user` (start, enable, restart or daemon-reload), `hyprctl dispatch`, a real `claude` or `auspex-agent` session, or sudo.
- No test sleeps for real time. All times come from `AUSPEX_HEAL_NOW`.
- No new package. No new resident process. No KDE change.
- Keep all existing bats tests green, also the R2 and R7 tests of tickets 02 and 07. Keep `shellcheck` clean.

## DONE WHEN

- `bats tests/heal.bats`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after steps 1 and 3.
- The `horch ledger done` summary says if the daily cap of 6 stays, or gives a reason to change it (Open question 5).

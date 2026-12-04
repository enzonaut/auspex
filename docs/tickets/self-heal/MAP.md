# Self-heal tickets

Spec: `docs/specs/self-heal.md` (PR #12). Brief: `ai_docs/plans/self-heal/brief.md`.

## Rules for all tickets

- The build branch must have PR #11 (`config/hypr/equator.lua`, `systemd/user/herdr-desktop.service`) and the spec from PR #12 (Open question 4). Each ticket sends BLOCKED when the spec is missing.
- No ticket runs `auspex apply`, `auspex undo`, `systemctl --user` start, enable, restart or daemon-reload, `hyprctl dispatch`, a real headless agent, or sudo. Tests use the stubs in `tests/fixtures/heal/bin` and a temp `HOME` and `AUSPEX_STATE`.
- Each ticket has its own bats file. `tests/heal.bats` belongs to tickets 01, 02, 07, 08, 09 and 10. The others use `heal-units`, `heal-hooks`, `heal-lua`, `heal-agent` and `heal-check`.
- Generated files (`agent/skills/auspex/reference/commands.md`, `targets.md`) change only through `bin/auspex check skill --fix`.
- The run check for every ticket is `bin/auspex check --no-display`, plus `bin/auspex check kde-untouched`.
- No KDE change, no new resident process, no new package.
- Common **Do not touch**: `config/kde/`, `~/.config/`, `~/.local/state/auspex/`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`.
- The live tests L1 to L6 are in `docs/checklists/self-heal.md` (ticket 12). The operator runs them.

## Order

Tickets that share a file form a chain:

- `lib/heal.sh`, `bin/auspex-heal`, `tests/heal.bats`: 01 → 02 → 07 → 08 → 09 → 10.
- `manifest/user.tsv`, `claude/deny.json`, `targets.md`: 03 → 06.
- `commands.md`: 01 → 06 → 11. `claude/agent-settings.json`: 01 → 11.
- `bin/auspex-agent`: 06 → 07 (07 calls `auspex-agent --heal`).

Tickets 03 and 05 share no file with 01 and can run beside it.

| Ticket | Depends |
|---|---|
| [01 Probes](01-probes.md) | - |
| [02 Kick and run lock](02-kick-and-run-lock.md) | 01 |
| [03 Heal units](03-heal-units.md) | - |
| [04 Apply and undo hooks](04-apply-undo-hooks.md) | 02 |
| [05 Lua reload hook](05-lua-reload-hook.md) | - |
| [06 Heal agent](06-heal-agent.md) | 01, 03 |
| [07 Debounce and remedies](07-debounce-and-remedies.md) | 02, 06 |
| [08 Loop guard](08-loop-guard.md) | 07 |
| [09 Fixed and undo](09-fixed-and-undo.md) | 08 |
| [10 System, notifications, reports](10-system-notify-reports.md) | 09 |
| [11 Check heal](11-check-heal.md) | 03, 05, 06, 10 |
| [12 Skill and checklist](12-skill-and-checklist.md) | 04, 11 |

## Requirements

Each requirement is in exactly 1 ticket.

| R | Requirement | Ticket |
|---|---|---|
| R1 | 4 probes | 01 |
| R2 | kick and 1 run at a time | 02 |
| R3 | apply and undo hooks | 04 |
| R4 | Lua hook | 05 |
| R5 | OnFailure | 03 |
| R6 | timer | 03 |
| R7 | debounce and cheap remedy before the agent | 07 |
| R8 | loop guard | 08 |
| R9 | agent changes the user tier only | 06 |
| R10 | system tier: prepare and notify | 10 |
| R11 | fixed means the probe runs again | 09 |
| R12 | failed fix: undo | 09 |
| R13 | notifications | 10 |
| R14 | reports, status and log | 10 |
| R15 | off and on | 02 |
| R16 | KDE does nothing | 02 |
| R17 | no daemon | 03 |
| R18 | bats with stubs | 01 |

Ticket 06 owns R9. Tickets 07 and 09 add R9 run tests (repo busy, hand edit, missing drift, the commit). Ticket 07 also changes the R2 tests to count agent calls. Ticket 11 runs the static checks of R4, R6 and R9 in every `auspex check`.

## Open questions by ticket

| Q | Topic | Ticket |
|---|---|---|
| Q1 | `config.reloaded` on an error config | 05 (note), 12 (L2 record) |
| Q2 | `--headless` versus `--heal` | 06 |
| Q3 | hand-edit guard in apply | 09 |
| Q4 | base branch needs PR #11 | all |
| Q5 | daily cap | 08 |
| Q6 | lock release | 02 |
| Q7 | check time | 09 |
| Q8 | reload limit, no timer and Lua loop | 07, 12 |
| Q9 | per-unit restart rules | 06 |
| Q10 | stale instance | 01, 12 |

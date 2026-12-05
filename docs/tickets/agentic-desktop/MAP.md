# Agentic desktop tickets

Spec: `docs/specs/agentic-desktop.md`. Decisions: `ai_docs/plans/agentic-desktop/decisions.md` (all 9 open questions are decided as the spec recommends).

## Rules for all tickets

- Never run sudo, pkexec or run0.
- Never run `auspex apply` or `auspex undo`.
- No live `hyprctl dispatch`, except the 1-time checks that spec 13.2 permits (ticket 06 only: `focuswindow` on the window that has focus now, and `movetoworkspacesilent` to the workspace that the window is on now).
- No live Bluetooth connect or disconnect. The operator tests `bt connect` and `bt disconnect` later.
- Do not set the volume, the mute state or the default audio output to a value that is different from the current value.
- Tests use fakes (`make_fake` and the `AUSPEX_<TOOL>` seams) and the temp `HOME` of `auspex_test_setup`. No test needs a display, a live Hyprland, PipeWire, NetworkManager or bluetoothd.
- Generated files (`agent/skills/auspex/reference/commands.md`) change only through `bin/auspex check skill --fix`. Do not edit them by hand.
- **commands.md conflict rule:** tickets 04, 05, 06, 07 and 08 can run at the same time, and each one regenerates `commands.md`. If the merge of your branch conflicts on `commands.md`, do not merge the 2 sides by hand. Take the base version, run `bin/auspex check skill --fix` again, and commit the result.
- No KDE change. No new package. No new resident process. No change to `manifest/user.tsv`.
- No change to `claude/deny.json`, `claude/headless-settings.json`, `claude/heal-settings.json` or `lib/heal.sh`.
- Common **Do not touch**: `config/kde/`, `~/.config/`, `~/.claude/`, `~/.local/state/auspex/`, `manifest/`, `docs/specs/`.
- The run check for every ticket is its own bats file plus `bin/auspex check --no-display`.
- Every new `bin/auspex-*` file has the full header of spec 4.1 (`summary`, `args`, `level`, `requires-sudo`, `effect`, 1 `example` or more, and `prompt=true` for a change command). Use the values of spec 6.1.
- If a spec conflict stops a ticket, send QUESTION to the orchestrator and end the turn.

## Order

P2 form: **parallel**, with 1 helper file per group. Ticket 03 creates `lib/desktop.sh` with the shared rules of spec 5 only. Each later P2 ticket puts its group helpers in its own `lib/desktop-<group>.sh` and does not change `lib/desktop.sh`. So tickets 04 to 07 share no hand-written file. Their only shared file is the generated `commands.md` (see the conflict rule). A chain on `lib/desktop.sh` has no conflict but runs 1 ticket at a time, so the parallel form is better.

Fixture files in `tests/fixtures/desktop/` have 1 owner each, by name prefix: audio `pw-dump*`, `wpctl*`; net `nmcli*`; bt `bt*`; hypr `hypr*`; proc `proc-a/`, `proc-b/`.

Chain:

- 01 (P1) → 02 (P3) → 03 (P2 core and audio).
- 03 → 04 net, 05 bt, 06 display and window, 07 proc (4 at the same time).
- 06 → 08 look (P5). It uses the window selector of `lib/desktop-hypr.sh`.
- 04, 05, 07, 08 → 09 (P4 request map). 09 → 10 (P6 `CLAUDE.md`).

The most tickets that can run at the same time: 4 (04, 05, 06, 07; then 08 can start beside 04, 05 and 07 when 06 is done).

| Ticket | Depends |
|---|---|
| [01 Command metadata and --json](01-command-metadata.md) | - |
| [02 Permissions for desktop commands](02-permissions.md) | 01 |
| [03 Desktop core and audio](03-desktop-core-audio.md) | 01, 02 |
| [04 Network commands](04-net.md) | 03 |
| [05 Bluetooth commands](05-bt.md) | 03 |
| [06 Display and window commands](06-display-window.md) | 03 |
| [07 Process command](07-proc.md) | 03 |
| [08 auspex look](08-look.md) | 03, 06 |
| [09 Request map and skill](09-requests-skill.md) | 04, 05, 06, 07, 08 |
| [10 Root agent file](10-root-agent-file.md) | 09 |

## Requirements

Spec section 1 lists R1 to R15. Each command and each file is in exactly 1 ticket.

| Spec part | Spec sections | Ticket |
|---|---|---|
| P1 | 4 | 01 |
| P3 | 7 | 02 |
| P2 shared rules, audio (rows 1 to 4) | 5, 6.2 | 03 |
| P2 network (rows 5, 6) | 6.3 | 04 |
| P2 Bluetooth (rows 7 to 9) | 6.4 | 05 |
| P2 display and windows (rows 10 to 13), selector | 6.5, 6.6, 6.7 | 06 |
| P2 processes (row 14) | 6.8 | 07 |
| P5 | 9 | 08 |
| P4 | 8 | 09 |
| P6 | 10 | 10 |

## Verify at build and live tests by ticket

| Item | Ticket |
|---|---|
| 17: 4.2 effect of each existing command | 01 |
| 17: 7.5 the `ask` prompt (needs `audio volume`, so it runs after 03 lands) | 03 |
| 17: 6.3 `nmcli ... device wifi list --rescan no` output | 04 |
| 17: 6.4 `bluetoothctl connect` failure text and exit status | 05 |
| 17: 6.6 `dispatch focuswindow` and `movetoworkspacesilent`; `clients` keys | 06 |
| 17: 9.1 monitor `scale` and the `grim -s` PNG size | 08 |
| 17: 8.1 rows 24 and 26 | 09 |
| 13.2 live: `audio list`, `audio volume <current>`, `audio mute` (same state), `audio output <current default>` | 03 |
| 13.2 live: `net state`, `net wifi` | 04 |
| 13.2 live: `bt list` (no connect, no disconnect) | 05 |
| 13.2 live: `display list`, `window list`, `window focus`, `window move` (same state) | 06 |
| 13.2 live: `proc top --by cpu` | 07 |
| 13.2 live: `look`, `look active`, folder mode 0700 | 08 |
| 13.2 live: permissions in an `auspex agent --here` session | 03 |

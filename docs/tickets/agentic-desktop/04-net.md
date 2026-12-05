# 04 Network commands

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** feature
**Review:** full
**Check:** `bats tests/desktop-net.bats` and `bin/auspex check --no-display`
**Own:** `lib/desktop-net.sh` (new), `bin/auspex-net-state`, `bin/auspex-net-wifi` (both new), `tests/desktop-net.bats` (new), `tests/fixtures/desktop/nmcli*` (new), `agent/skills/auspex/reference/commands.md` (generated only)
**Do not touch:** `lib/desktop.sh`, `lib/desktop-*.sh` of other groups, `lib/common.sh`, `lib/heal.sh`, `bin/` (except the 2 new net files), `claude/`, `agent/` (except the generated `commands.md`), `tests/` (except `tests/desktop-net.bats` and the `nmcli*` fixtures), `config/`, `system/`, `hooks/`, `systemd/`, `themes/`, `config/kde/`, `~/.config/`, `~/.claude/`, `~/.local/state/auspex/`, `manifest/`, `docs/specs/`

## GOAL

`auspex net state` shows the network state and each device. `auspex net wifi` lists the known Wi-Fi networks with no new scan. Both work on Hyprland and KDE, with text and `--json` output, and have bats tests with fakes.

## CONTEXT

- Spec: `docs/specs/agentic-desktop.md` sections 5, 6.1 (rows 5, 6), 6.3 and 13.1 (`tests/desktop-net.bats` row).
- Prior work: ticket 03 adds `lib/desktop.sh` with `desktop_tool`, `desktop_json_or_text`, the exit codes and the `timeout 5` rule for `nmcli`. Use these. Do not change `lib/desktop.sh`. If it does not have a helper you need, put the helper in `lib/desktop-net.sh`. If a shared rule is wrong, send QUESTION.
- Tickets 05, 06 and 07 run at the same time as this ticket. Follow the commands.md conflict rule in `MAP.md`.
- Headers: spec 6.1 rows 5 and 6. Both are `effect=read`, `level=1`, no `prompt`.
- `nmcli -t` escapes `:` as `\:`. Put the split and unescape helper in `lib/desktop-net.sh`. 1 fixture has a connection name with `\:`.
- Empty connection is JSON `null`. A hidden SSID is JSON `null` and text `(hidden)`. Sort Wi-Fi by signal, high first. An empty Wi-Fi list exits 0 with `[]`.
- `net wifi` must use `--rescan no`. It must not start a scan.
- Tests (13.1): text and JSON of both rows; `\:` is unescaped; an empty Wi-Fi list exits 0 with `[]`; `nmcli` exit 8 gives exit 1; `AUSPEX_NMCLI=/nonexistent` gives exit 3 and the message names networkmanager.
- **Verify at build** (17, 6.3): run `nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan no` on the machine. Confirm the field form. If the machine has no Wi-Fi device, record the output (it can be empty) and the exit status. If the form is different from the spec, make the fixture match the real form and write the difference in the report.
- **Live tests** (13.2): `auspex net state` and `auspex net wifi`, each with and without `--json`. Each exits 0.

## STEPS

1. Write `lib/desktop-net.sh`, the 2 commands and the `nmcli*` fixtures. Check: `shellcheck` is clean.
2. Write `tests/desktop-net.bats`. Check: `bats tests/desktop-net.bats` passes.
3. Run `bin/auspex check skill --fix`. Check: `bin/auspex commands --check`, `bin/auspex check permissions` and `bin/auspex check --no-display` pass.
4. Do the verify-at-build step and the live tests. Check: each live command exits 0.

## CONSTRAINTS

- Never run sudo, `auspex apply` or `auspex undo`.
- Never run an `nmcli` command that changes state (no `connect`, `up`, `down`, `radio`, `rescan`).
- All JSON comes from `jq`.
- Do not change `lib/desktop.sh`.
- No new package. No KDE change.
- Keep all existing bats tests green and `shellcheck` clean.

## DONE WHEN

- `bats tests/desktop-net.bats` and `bin/auspex check --no-display` pass.
- The live tests ran and exited 0.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after steps 2 and 4.
- The `horch ledger done` summary gives the live `nmcli` wifi form (same as the spec, or the difference) and the test count.

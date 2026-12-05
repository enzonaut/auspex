# 03 Desktop core and audio commands

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** feature
**Review:** full
**Check:** `bats tests/desktop-lib.bats tests/desktop-audio.bats` and `bin/auspex check --no-display`
**Own:** `lib/desktop.sh` (new), `lib/desktop-audio.sh` (new), `bin/auspex-audio-list`, `bin/auspex-audio-output`, `bin/auspex-audio-volume`, `bin/auspex-audio-mute` (all new), `tests/desktop-lib.bats` (new), `tests/desktop-audio.bats` (new), `tests/fixtures/desktop/pw-dump*`, `tests/fixtures/desktop/wpctl*` (new), `agent/skills/auspex/reference/commands.md` (generated only)
**Do not touch:** `lib/common.sh`, `lib/heal.sh`, `bin/` (except the 4 new audio files), `claude/`, `agent/` (except the generated `commands.md`), `tests/desktop-unit.bats`, `tests/` (except the 2 new bats files and the audio fixtures), `config/`, `system/`, `hooks/`, `systemd/`, `themes/`, `config/kde/`, `~/.config/`, `~/.claude/`, `~/.local/state/auspex/`, `manifest/`, `docs/specs/`

## GOAL

`lib/desktop.sh` holds the shared rules of spec 5 for every desktop command. The 4 audio commands (`auspex audio list`, `output`, `volume`, `mute`) work on Hyprland and KDE, with text and `--json` output, and have bats tests with fakes.

## CONTEXT

- Spec: `docs/specs/agentic-desktop.md` sections 5 (5.1 to 5.6), 6.1 (rows 1 to 4), 6.2, 6.9, 12 (order 2) and 13.1 (`tests/desktop-audio.bats` row).
- Decisions: `ai_docs/plans/agentic-desktop/decisions.md`. Question 3: `desktop_hypr` is a copy of `heal_hypr_instance` (`lib/heal.sh` line 39). Do not source `lib/heal.sh`. Question 7: the volume cap is 100% (`wpctl set-volume -l 1.0`).
- Prior work: ticket 01 adds the header rules (`effect`, `example`, `prompt`) and `auspex commands --check`. Ticket 02 adds the allow and ask rules for every desktop command.
- `lib/desktop.sh` gives exactly the shared rules (5.4): `desktop_tool <name>`, `desktop_hypr`, `desktop_hyprctl <args...>`, `desktop_json_or_text` helpers, the exit codes of 5.2, the usage and error text of 5.2, the KDE and no-instance check of 5.5, and the time limits of 5.6 (`timeout 5` for `nmcli` and `wpctl`; `timeout 5` or `timeout 20` for `bluetoothctl` with the `AUSPEX_BT_TIMEOUT` seam). Put group code in group files. Later tickets add `lib/desktop-net.sh`, `lib/desktop-bt.sh`, `lib/desktop-hypr.sh` and `lib/desktop-proc.sh`, and do not change `lib/desktop.sh`. So `lib/desktop.sh` must be complete for all groups now: the seam and package table of 5.4 has every tool (`wpctl`, `pw-dump`, `nmcli`, `bluetoothctl`, `hyprctl`, `grim`, `jq`).
- Put the audio helpers (the `pw-dump` sink parse, the default sink, the name match) in `lib/desktop-audio.sh`.
- Each command file (5.1): `#!/usr/bin/env bash`, the full header, `set -euo pipefail`, source `lib/common.sh` and `lib/desktop.sh`. Accept `--json` in any position and `-h`/`--help`.
- Headers: use spec 6.1 rows 1 to 4. `audio list` is `effect=read`, `level=1`. `output`, `volume`, `mute` are `effect=change`, `level=2`, `prompt=true`.
- Rows 1 to 4 (6.2) give the calls, the text, the JSON keys, the exit codes and the seams. Fixtures: `tests/fixtures/desktop/pw-dump.json` (with 2 or more sinks and the `default` metadata object) and `wpctl` answers per id.
- `tests/desktop-lib.bats` tests the shared rules: `desktop_tool` with a seam to a missing path exits 3 and names the package; `desktop_hypr` with `XDG_CURRENT_DESKTOP=KDE` exits 4 and names KDE Plasma; no instance exits 4; `instances -j` with a dead pid exits 4; `instances -j` with the pid `$$` prints the signature; `HYPRLAND_INSTANCE_SIGNATURE` is not read; the `bluetoothctl` time limit uses `AUSPEX_BT_TIMEOUT`.
- `tests/desktop-audio.bats` (13.1): text and JSON of `list`; the default is marked from the metadata; `output 57` calls `wpctl set-default 57`; `output speak` matches by description; an ambiguous name exits 5 and lists the candidates; `volume 40`, `+5`, `-5` call the right `wpctl` arguments with `-l 1.0`; `volume 140` and `volume loud` exit 2; `mute` with no argument calls `toggle`; `AUSPEX_WPCTL=/nonexistent` exits 3 and the message names wireplumber.
- **Live tests** (13.2): run `auspex audio list` with and without `--json`. Read the current volume, mute state and default output. Then run 1 time each: `auspex audio volume <current percent>`, `auspex audio mute <current state: on or off>`, and `auspex audio output <current default id>`. Each value must be the same as the current value. Confirm that the state did not change.
- **Verify at build** (17, 7.5) and live permission test (13.2): in an `auspex agent --here` session, `auspex audio list` runs with no prompt and `auspex audio volume <current>` asks. If you cannot answer an interactive session from this pane, do not try another way. Write the 4 steps of the test in the report for the operator, and say that it is not done.

## STEPS

1. Write `lib/desktop.sh` and `tests/desktop-lib.bats`. Check: `bats tests/desktop-lib.bats` passes and `shellcheck lib/desktop.sh` is clean.
2. Write `lib/desktop-audio.sh`, the 4 audio commands and the fixtures. Check: `bats tests/desktop-audio.bats` passes.
3. Run `bin/auspex check skill --fix`. Check: `bin/auspex commands --check`, `bin/auspex check permissions` and `bin/auspex check --no-display` pass.
4. Run the live tests and the permission test. Check: the volume, mute state and default output are the same as before.

## CONSTRAINTS

- Never run sudo, `auspex apply` or `auspex undo`.
- Do not set the volume, the mute state or the default output to a value that is different from the current value.
- All JSON comes from `jq`. No JSON from `printf`.
- No command starts a resident process or writes to the repo or to a manifest target.
- Do not change `lib/common.sh` or `lib/heal.sh`.
- No new package. No KDE change.
- Keep all existing bats tests green and `shellcheck` clean.

## DONE WHEN

- `bats tests/desktop-lib.bats tests/desktop-audio.bats` and `bin/auspex check --no-display` pass.
- The live tests ran, and the audio state is the same as before.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after steps 1, 2 and 4.
- The `horch ledger done` summary gives the live test results, the result of the permission test (or "not done, steps for the operator"), and the list of functions in `lib/desktop.sh`.

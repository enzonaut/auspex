# 01 Probes and auspex heal check

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** feature
**Review:** full
**Check:** `bats tests/heal.bats`
**Own:** `lib/heal.sh`, `bin/auspex-heal`, `tests/heal.bats`, `tests/fixtures/heal/`, `claude/agent-settings.json` (1 allow rule only), `agent/skills/auspex/reference/commands.md` (generated only)
**Do not touch:** `bin/auspex-agent`, `bin/auspex-apply`, `bin/auspex-undo`, `lib/common.sh`, `lib/system-steps.sh`, `hooks/`, `systemd/`, `manifest/`, `claude/deny.json`, `claude/headless-settings.json`, `claude/heal-settings.json`, `agent/` (except the generated `commands.md`), `config/`, `system/`, `themes/`, `config/kde/`, `~/.config/`, `~/.local/state/auspex/`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

`auspex heal check` runs the 4 probes, prints 1 line per fault and exits 1 when it finds a fault. It finds the Hyprland instance with `hyprctl instances -j` and never reads `HYPRLAND_INSTANCE_SIGNATURE`. `tests/heal.bats` and the stub commands in `tests/fixtures/heal/bin` exist, and the later tickets add their tests to them.

Requirements: R1 (4 probes), R18 (bats with stubs).

## CONTEXT

- Spec: `docs/specs/self-heal.md` sections 0, 3, 4 (4.1 to 4.5), 12.2 (state dir layout) and 17.1. Brief: `ai_docs/plans/self-heal/brief.md`.
- The spec comes from PR #12. The build branch must have PR #11 (`config/hypr/equator.lua`, `systemd/user/herdr-desktop.service`) and the spec (Open question 4). If `docs/specs/self-heal.md` or `systemd/user/herdr-desktop.service` is missing, send BLOCKED.
- Decisions (brief): fix the user tier and notify; all 4 triggers; no daemon; KDE unchanged; never sudo.
- `bin/auspex-heal` is 1 file with subcommands. `bin/auspex` routes `auspex heal check` to `bin/auspex-heal check`. Give it the `# auspex:summary=`, `# auspex:args=`, `# auspex:level=` and `# auspex:requires-sudo=false` header lines, as the other `bin/` commands have. Write the full header now, so later tickets do not change `commands.md` again: `# auspex:args=check|kick <trigger>|run|off [--reason <text>]|on|status|log [<n>]` and `# auspex:level=2`. This ticket adds only `check`. Tickets 02, 07, 08, 09 and 10 add the other subcommands.
- Permissions: `bin/auspex-check-permissions` fails when a level 1 or level 2 command has no allow rule in `claude/agent-settings.json`. Add exactly 1 rule, `Bash(auspex heal*)`, next to `Bash(auspex apply*)`. Change nothing else in that file. Do not add the rule to `~/.claude/settings.json`.
- Generated skill file: `bin/auspex check skill` fails when `agent/skills/auspex/reference/commands.md` does not match the `bin/` headers. Run `bin/auspex check skill --fix` and commit the result. Do not edit `commands.md` by hand.
- **Open question (level):** level 2 lets the interactive agent run `auspex heal run` and `auspex heal off` after the operator approves, as for `auspex apply`. Level 1 would let it run them with no approval, but `run` can start the heal agent. Level 3 would need deny rules and would block `auspex heal check` too. This ticket uses level 2. If the build finds a reason for another level, write it in the report.
- `lib/heal.sh` holds the probes, the fault id function and the state dir path (`$AUSPEX_STATE/heal`). Later tickets add the guard and the run steps to it.
- Fault id: `<class>:<first 12 hex of sha256 of class + subject + normalized text>` (section 0). For `hypr-config`, remove line and column numbers before the hash.
- Fault line: `<fault id>\t<class>\t<subject>\t<text>`.
- The unit list (4.2) is every `systemd/user/*.service` file in the repo plus `herdr-desktop.service`, less `auspex-heal.service` and `auspex-heal-kick@.service`. Template units (`*@.service`) are not in the list. The probe never reads `systemctl --user --failed`.
- The apply-drift probe (4.3) gives kind `missing` or `hand-edit` in the fault text.
- The system-step probe (4.4) calls `bin/auspex-check-system-steps`.
- Tests: use `tests/test_helper.bash` (`auspex_test_setup` gives a temp `HOME`, `AUSPEX_STATE` and a fake dir on PATH). Put the stubs `hyprctl`, `systemctl`, `journalctl`, `notify-send` and `auspex-agent` in `tests/fixtures/heal/bin`. Each stub logs its arguments, 1 line per call, and answers from files in a per-test stub dir, so 1 test can change the answer between calls (17.1). Set `AUSPEX_HEAL_DEBOUNCE=0` and `AUSPEX_HEAL_NOW` support in `setup` now, so later tickets can use them.
- **Verify at build** (4.1, Open question 10): a stale instance (its pid is not alive) or a failed `hyprctl -i <sig>` call means "no Hyprland". It is not a `hypr-config` fault. Add a bats test for each case.
- **Verify at build** (4.3): `bin/auspex-check-apply` runs `bats tests/apply.bats`, so it is not a fast compare. Confirm this. If it is so, write the compare in `lib/heal.sh` from `targets.tsv` and the latest generation `meta.json`. Measure `auspex heal check` on the machine (read-only, it is safe): it must take less than 2 s. Write the time in the report.

## PRIOR WORK

None. This is the first ticket of the run.

## STEPS

1. Write the stubs in `tests/fixtures/heal/bin` and the `setup` of `tests/heal.bats` (section 17.1). The stub `hyprctl` fails when it gets a call with no `-i`, except `instances`. Check: a first test that runs only the stubs passes.
2. Write `lib/heal.sh` with the fault id function and the 4 probes. Check: `shellcheck lib/heal.sh` is clean.
3. Write `bin/auspex-heal check`, add the allow rule, and run `bin/auspex check skill --fix`. Check: `bin/auspex check permissions` and `bin/auspex check skill` pass, and the R1 tests of section 4.5 pass: `[""]` is no fault; 1 error is 1 `hypr-config` fault; the same error at another line number has the same fault id; `HYPRLAND_INSTANCE_SIGNATURE` is unset and every `hyprctl` call has `-i <sig>` from the newest `instances -j` entry; `is-failed` `failed` for `herdr-desktop.service` is 1 `unit-failed` fault; a failed `app-steam@x.service` is no fault; a missing target and a changed target give `missing` and `hand-edit`; a stub `auspex-check-system-steps` fail gives 1 `system-step` fault.
4. Add the 2 "no Hyprland" tests (stale pid, failed socket call). Check: `bats tests/heal.bats` passes.

## CONSTRAINTS

- Warning: do not run `auspex apply`, `auspex undo`, `systemctl --user` (start, enable, restart or daemon-reload), `hyprctl dispatch`, `hyprctl reload`, a real `claude` or `auspex-agent` session, or sudo.
- A probe is read-only. It writes no file outside `$AUSPEX_STATE/heal` and changes no unit.
- Tests use only the stubs and a temp `HOME` and `AUSPEX_STATE`. No test needs a display.
- No new package. No new resident process. No KDE change.
- Keep all existing bats tests green. Keep `shellcheck` clean. `bin/auspex-heal` passes the command header check of `bin/auspex check`.

## DONE WHEN

- `bats tests/heal.bats`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own** (plus files that `auspex check skill --fix` generates).

## REPORT

- `horch ledger progress` after steps 1, 3 and 4.
- The `horch ledger done` summary gives the 2 verify results (stale instance, `auspex-check-apply`) and the measured time of `auspex heal check`.

# 03 Heal units, timer and OnFailure

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** feature
**Review:** full
**Check:** `bats tests/heal-units.bats`
**Own:** `systemd/user/auspex-heal.service`, `systemd/user/auspex-heal.timer`, `systemd/user/auspex-heal-kick@.service`, `systemd/user/herdr-desktop.service` (1 `OnFailure=` line only), `systemd/user/auspex-update-check.service` (1 `OnFailure=` line only), `hooks/post-apply.d/20-systemd-user`, `manifest/user.tsv` (3 rows), `claude/deny.json` (6 rules), `agent/skills/auspex/reference/targets.md` (generated only), `tests/heal-units.bats`
**Do not touch:** `lib/heal.sh`, `bin/`, `hooks/post-apply.d/10-reload-hyprland`, `hooks/post-apply.d/30-mako`, `hooks/post-apply.d/40-kglobalaccel`, `hooks/post-undo.d/`, `claude/agent-settings.json`, `claude/headless-settings.json`, `config/`, `system/`, `themes/`, `config/kde/`, `~/.config/`, `~/.local/state/auspex/`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

The 3 heal units exist in the repo and the manifest deploys them. A failed `herdr-desktop.service` or `auspex-update-check.service` starts `auspex-heal-kick@<unit>.service`, which kicks. The timer starts `auspex-heal.service` 5 min after boot and every 30 min. `20-systemd-user` enables the timer. Nothing in this ticket starts, enables or restarts a unit on this machine.

Requirements: R5 (OnFailure kicks), R6 (timer), R17 (no resident daemon: only oneshot units and a timer).

## CONTEXT

- Spec: `docs/specs/self-heal.md` sections 3, 5.3, 5.4, 15 and 18. If the spec or `systemd/user/herdr-desktop.service` is missing, send BLOCKED.
- `auspex-heal-kick@.service` (5.3): `[Unit] Description=Ask auspex self-heal to look at %i`, `[Service] Type=oneshot`, `ExecStart=%h/.local/bin/auspex heal kick unit-failed:%i`. No `[Install]`.
- `herdr-desktop.service` and `auspex-update-check.service` each get 1 line in `[Unit]`: `OnFailure=auspex-heal-kick@%n.service`. Change nothing else in them. `herdr-desktop.service` keeps `Restart=always`, its start limit and its `ExecCondition=`.
- `auspex-heal.timer` (5.4): `OnBootSec=5min`, `OnUnitActiveSec=30min`, `RandomizedDelaySec=2min`, `[Install] WantedBy=timers.target`.
- `auspex-heal.service` (5.4): `Type=oneshot`, `ExecStart=%h/.local/bin/auspex heal run`, `TimeoutStartSec=20min`, `Nice=10`. No `OnFailure=` (no kick loop). No `[Install]`; the timer starts it.
- `20-systemd-user`: it already runs `daemon-reload` and `enable --now auspex-update-check.timer` when that timer file exists. Add the same 3 lines for `auspex-heal.timer`. Keep the early `exit 0` when the generation has no `.config/systemd/user/` target.
- Manifest rows (15), session `any`, mode `copy`, with tabs as in the other rows:
  - `systemd/user/auspex-heal.service` → `~/.config/systemd/user/auspex-heal.service`
  - `systemd/user/auspex-heal.timer` → `~/.config/systemd/user/auspex-heal.timer`
  - `systemd/user/auspex-heal-kick@.service` → `~/.config/systemd/user/auspex-heal-kick@.service`
  - `claude/heal-settings.json` is ticket 06. Do not add it here.
- Permissions: `bin/auspex-check-permissions` fails when a manifest target has no `Edit(<target>)` and `Write(<target>)` rule in `claude/deny.json`. `bin/auspex check permissions --print` prints the rules. Add the 6 new rules. Change no other rule.
- Generated skill file: `bin/auspex check skill` fails when `reference/targets.md` does not match the manifest. Run `bin/auspex check skill --fix` and commit the result. Do not edit it by hand.
- `tests/heal-units.bats` is a new file (not `tests/heal.bats`, which tickets 01, 02 and 07 to 10 own). Model it on `bin/auspex-check-timer` and `tests/update-check.bats`: read the unit files as text, and run `systemd-analyze --user verify` on temp copies where `%h/.local/bin/auspex` is replaced by `$AUSPEX/bin/auspex`. Skip that test when `systemd-analyze` is missing.
- For the `20-systemd-user` test, use `auspex_test_setup` and `make_fake systemctl` from `tests/test_helper.bash`, a temp `meta.json` with a `.config/systemd/user/` target, and a temp `auspex-heal.timer` in the temp `HOME`. The fake logs `daemon-reload` and `enable --now auspex-heal.timer`.
- **Verify at build** (5.3): `OnFailure=` fires only after the restart limit stops `herdr-desktop.service`. `%n` gives the full unit name, so the kick unit is `auspex-heal-kick@herdr-desktop.service.service`. Confirm with `systemd-analyze --user verify` that this name is valid. Write the result in the report.
- **Verify at build** (14): `herdr-desktop.service` has an `ExecCondition=` for Hyprland, so in KDE Plasma it does not fail and `OnFailure=` does not fire. Confirm the line is there. Do not change it.

## PRIOR WORK

None. This ticket shares no file with tickets 01 and 02 and can run beside them. The orchestrator adds its summary here.

## STEPS

1. Write the 3 unit files and add the 2 `OnFailure=` lines. Check: `systemd-analyze --user verify` on temp copies of the 5 files passes (if the tool is present).
2. Change `20-systemd-user`. Check: a bats test with a fake `systemctl` sees `enable --now auspex-heal.timer` when the timer file is in the temp `HOME`, and no such call when it is not.
3. Add the 3 manifest rows and the 6 deny rules, then run `bin/auspex check skill --fix`. Check: `bin/auspex check permissions` and `bin/auspex check skill` pass.
4. Write the rest of `tests/heal-units.bats`: the timer values (`OnBootSec=5min`, `OnUnitActiveSec=30min`, `RandomizedDelaySec=2min`, `WantedBy=timers.target`); `auspex-heal.service` is `Type=oneshot`, has `TimeoutStartSec=20min` and `Nice=10`, and has no `OnFailure=`; the kick unit `ExecStart` is `%h/.local/bin/auspex heal kick unit-failed:%i`; the 2 changed units have exactly 1 `OnFailure=auspex-heal-kick@%n.service`; no new unit has `Restart=` (R17). Check: `bats tests/heal-units.bats` passes.

## CONSTRAINTS

- Warning: do not run `auspex apply`, `auspex undo`, `systemctl --user` (start, enable, restart or daemon-reload), `hyprctl dispatch` or sudo. Do not copy the units to `~/.config/systemd/user/`. `systemd-analyze --user verify` on temp copies is read-only and is allowed.
- No new package. No new resident process: the 3 units are oneshot or a timer. No KDE change.
- Keep `tests/desktop-unit.bats`, `tests/update-check.bats`, `tests/hooks.bats` and all other bats tests green. Keep `shellcheck` clean on `20-systemd-user`.

## DONE WHEN

- `bats tests/heal-units.bats`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after steps 1, 3 and 4.
- The `horch ledger done` summary gives the results of the 2 verify items and says whether `systemd-analyze` was present.

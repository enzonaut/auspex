# 01 Desktop unit for the herdr app

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** feature
**Review:** light
**Check:** `bats tests/desktop-unit.bats`
**Own:** `systemd/user/herdr-desktop.service`, `tests/desktop-unit.bats`, `manifest/user.tsv`
**Do not touch:** `config/hypr/`, `config/herdr-app/`, `bin/`, `themes/`, `system/`, `config/kde/`, `/usr/share/plasma/`, `/etc/sddm.conf.d/`, `~/.config/kdeglobals`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

The repo has the systemd user unit `herdr-desktop.service` that keeps the herdr app running inside Hyprland, and `manifest/user.tsv` installs it.

## CONTEXT

- Spec: `docs/specs/herdr-desktop.md` sections 4.1, 4.2, 4.4, 4.5, 11 and 12.
- Decisions to apply (from `ai_docs/plans/herdr-desktop/decisions.md`):
  - The operator approved the spec on 2026-12-03.
  - The orchestrator applies after merge. Workers do not run `auspex apply`.
- Unit (section 4.2): `Restart=always`, `RestartSec=1`, `StartLimitIntervalSec=60`, `StartLimitBurst=5`, `TimeoutStopSec=5`, `ExecStart=%h/.local/bin/herdr-app`. The `ExecCondition` lets the unit run only when `HYPRLAND_INSTANCE_SIGNATURE` is set and the Wayland socket exists. Copy the unit text and its comments from section 4.2.
- The unit has no `[Install]`, no `WantedBy` and no `PartOf`. Only `hyprland.lua` starts and stops it (ticket 02). It is never enabled, so Plasma never starts it (section 4.4).
- Manifest (section 11): add 1 row, `copy`, `any`: `systemd/user/herdr-desktop.service` to `~/.config/systemd/user/herdr-desktop.service`. Use the column format of the existing rows. The other 4 rows of section 11 come in tickets 04 and 06. Ticket 05 adds 1 more row for `equator.lua`.
- **Verify at build** (section 16 item 1): a failed `ExecCondition` does not trigger `Restart=always`. Read `man systemd.service` for `ExecCondition`. Do not test it live. Write the result in the done summary.

## PRIOR WORK

None. This is the first ticket of the run.

## STEPS

1. Write `systemd/user/herdr-desktop.service` from section 4.2. Check: `systemd-analyze --user verify systemd/user/herdr-desktop.service` prints no error about the unit syntax (a warning about the missing `herdr-app` binary path is accepted; write it in the report).
2. Add the manifest row. Check: `bin/auspex check skill` reports `targets.md` out of date; run `bin/auspex check skill --fix`, then `bin/auspex check skill` passes.
3. Write `tests/desktop-unit.bats` (section 13 row 7): the unit has `Restart=always`, `RestartSec=1`, `StartLimitBurst=5`, `StartLimitIntervalSec=60`, the `ExecCondition` with `HYPRLAND_INSTANCE_SIGNATURE`, no `[Install]` and no `WantedBy`; the manifest has the row. Check: `bats tests/desktop-unit.bats` passes.

## CONSTRAINTS

- Warning: do not run `systemctl --user` (no start, enable, daemon-reload or link), `auspex apply` or sudo.
- Do not start `herdr-app`.
- Keep all existing bats tests green. Keep `shellcheck` clean.

## DONE WHEN

- `bats tests/desktop-unit.bats`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own** (plus files that `auspex check skill --fix` generates).

## REPORT

- `horch ledger progress` after steps 1 and 3.
- The `horch ledger done` summary gives the result of verify item 1 (ExecCondition and Restart) and the `systemd-analyze` output.

# 08 Skill page and live-test checklist

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-sketch`
**Kind:** docs
**Review:** light
**Check:** `bats tests/skill.bats`
**Own:** `agent/skills/auspex/reference/hyprland.md`, `agent/skills/auspex/SKILL.md`, `docs/checklists/herdr-desktop.md`
**Do not touch:** `bin/`, `lib/`, `config/`, `system/`, `templates/`, `themes/`, `tests/`, `manifest/`, `systemd/`, `docs/checklists/avgvr.md`, `docs/checklists/hyprland-gaming.md`, `config/kde/`, `/usr/share/plasma/`, `/etc/sddm.conf.d/`, `~/.config/kdeglobals`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

The auspex skill tells an agent how the herdr desktop works (the desktop unit, workspace 1, the keys list, the `equator` layout, the default session). `docs/checklists/herdr-desktop.md` gives the operator every live test and every operator verify item, in order, with a Result column.

## CONTEXT

- Spec: `docs/specs/herdr-desktop.md` sections 4, 5, 6, 7, 8, 9, 10, 13 (live tests), 14 and 16. Addendum: `ai_docs/plans/herdr-desktop/layout-addendum.md`.
- Decisions to apply (from `ai_docs/plans/herdr-desktop/decisions.md`):
  - The operator approved the spec on 2026-12-03.
  - The orchestrator applies after merge. The operator runs the system step.
- Skill page `agent/skills/auspex/reference/hyprland.md`:
  - Its first line says "SDDM keeps Plasma as the default". Change it: SDDM preselects Hyprland; Plasma is the fallback for 1 login (ticket 07).
  - Add a short section "herdr desktop": `herdr-desktop.service` starts and stops only from the Hyprland hooks and is never enabled; workspace 1 holds only the herdr app; SUPER+Return goes home; SUPER+Q does not close the herdr app; SUPER+/ shows all keys.
  - Add: each new `hl.bind(` needs a `-- key: <KEYS> | <TEXT>` label line before it, then `auspex keys render`. `auspex check keys` fails when `keys.txt` or `keys-data.js` is out of date.
  - Add: the tiling layout is `equator` (`config/hypr/equator.lua`), with the addendum rule in 1 line per window count.
  - Change `agent/skills/auspex/SKILL.md` only if its table row for `reference/hyprland.md` needs new words.
- Checklist `docs/checklists/herdr-desktop.md`: use the format of `docs/checklists/hyprland-gaming.md` (intro, `| # | Item | Result | Notes |` tables, `pass`, `fail` or `skip`, detail sections below). Parts, in order:
  1. System step: `sudo auspex system apply 060` and the `sddm-greeter-qt6 --test-mode` item (ticket 07 operator steps).
  2. The 11 live tests of spec section 13, with the exact commands that the spec gives.
  3. The `equator` layout (ticket 05): 1 to 6 windows on workspace 2, each compared with the addendum rule; SUPER+number and SUPER+SHIFT+number still work; workspace 1 shows the herdr app with no gap.
  4. The herdr app "Keys" tab (ticket 06), only if ticket 06 added it. Read the 06 summary.
  5. Operator verify items of spec section 16: item 2 (`herdr-app ls` shows the same spaces after a unit restart), item 3 (the workspace 1 window rule does not pull the view on a Hyprland restart) and item 6 (SUPER+/ works with the key name `slash`).
- Each step in the checklist uses Simplified Technical English. Put a warning before each sudo command: run it only at a TTY or in the pane that `auspex system prepare` opens.

## PRIOR WORK

Tickets 01 to 07 built the herdr desktop. The orchestrator adds the 06 and 07 summaries here. Read the summaries for the verify results that change a checklist item.

## STEPS

1. Update `reference/hyprland.md` (and `SKILL.md` if needed). Run `bin/auspex check skill --fix`. Check: `bin/auspex check skill` passes.
2. Write `docs/checklists/herdr-desktop.md`. Check: each of the 11 live tests of spec section 13 has 1 row, and each row has an empty Result column.

## Operator steps

None for this ticket. The operator uses the checklist after the orchestrator applies the merged work.

## CONSTRAINTS

- Do not run `auspex apply`, `auspex system apply`, `hyprctl`, `systemctl` or sudo.
- Do not change a file outside **Own**. The checklist only describes; it does not change a config.
- Keep all existing bats tests green.

## DONE WHEN

- `bats tests/skill.bats`, `bin/auspex check skill`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own** (plus files that `auspex check skill --fix` generates).

## REPORT

- `horch ledger progress` after steps 1 and 2.
- The `horch ledger done` summary gives the number of checklist rows.

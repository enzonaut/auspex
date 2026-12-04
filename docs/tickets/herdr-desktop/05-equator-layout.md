# 05 Equator tiling layout

<!-- horch-ticket: 1 -->
**Persona:** primary `opus-domain`
**Kind:** feature
**Review:** full
**Check:** `bats tests/hyprland.bats`
**Own:** `config/hypr/hyprland.lua`, `config/hypr/equator.lua`, `manifest/user.tsv`, `tests/hyprland.bats`
**Do not touch:** `config/hypr/keys.txt`, `config/hypr/agent-binds.lua`, `config/agent-keys.conf`, `bin/auspex-keys`, `config/herdr-app/`, `systemd/user/`, `themes/`, `system/`, `config/kde/`, `/usr/share/plasma/`, `/etc/sddm.conf.d/`, `~/.config/kdeglobals`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

Hyprland tiles with a custom Lua layout named `equator`: 1 window fills the area, 2 windows are side by side, and 3 or more windows fill 2 rows that meet at the horizontal middle line of the screen.

## CONTEXT

- Source: `ai_docs/plans/herdr-desktop/layout-addendum.md` (operator, 2026-12-03). It adds to `docs/specs/herdr-desktop.md`.
- Operator words: "2 apps can tile side by side. 3 or more start to do like top corners, bottom half, then all 4 corners and fill from there. Utilize the equator of the screen."
- Decisions to apply (from `ai_docs/plans/herdr-desktop/decisions.md`):
  - The operator approved the spec on 2026-12-03.
  - The orchestrator applies after merge. Workers do not run `auspex apply`.
- Rule (addendum):
  - 1 window: it fills the work area.
  - 2 windows: 2 columns, each 1/2 width.
  - n >= 3: 2 rows of equal height. The top row has ceil(n/2) windows; the bottom row has floor(n/2). Each row splits its width equally. So 3 = top-left, top-right, bottom full width; 4 = 2x2; 5 = 3 top, 2 bottom; 6 = 3 top, 3 bottom.
  - Order: the top row left to right, then the bottom row left to right, in target index order.
  - Gaps: use the `gaps_in` and `gaps_out` values of the config. Do not hard-code a gap size. Workspace 1 has gaps 0 (ticket 03), so the layout must use the gap of the workspace that it places.
- API (Hyprland 0.57.2, `/usr/share/hypr/stubs/hl.meta.lua` lines 479-499 and 1031-1033): `hl.layout.register(name, provider)`. The provider has `recalculate(ctx)`. `ctx.area` is the work area box (`x`, `y`, `w`, `h`). `ctx.targets` holds the tiled windows. `target:place(box)` places a window. Floating windows are not targets.
- Files:
  - `config/hypr/equator.lua`: a pure Lua function that maps `(n, area, gap)` to a list of `n` boxes, and that uses no `hl` value. It returns a table, so `hyprland.lua` and the test can both load it.
  - `config/hypr/hyprland.lua`: loads `equator.lua` with `dofile(config_dir .. "equator.lua")`, as it loads `agent-binds.lua` at line 62. It registers the layout `equator` and sets `general.layout = "equator"` for all workspaces.
  - Manifest: add 1 row, `copy`, `any`: `config/hypr/equator.lua` to `~/.config/hypr/equator.lua`.
- Workspace 1 holds only the herdr app, so 1 window fills it.
- Do not add or change a bind. The focus and move binds must keep working. Because this ticket adds no `hl.bind(` line, `auspex check keys` stays current.
- **Verify at build:** whether `ctx.area` already removes `gaps_out`, and the Lua call that reads `gaps_in` and `gaps_out` for the current workspace. Read the stubs. Write the result in the report.

## PRIOR WORK

Ticket 04 added the `-- key:` labels, `keys.txt` and SUPER+/. The orchestrator adds the 04 summary here.

## STEPS

1. Write `config/hypr/equator.lua`. Check: `lua -e 'local e = dofile("config/hypr/equator.lua")'` exits 0.
2. Add unit tests to `tests/hyprland.bats`: call `lua` on `equator.lua` for n = 1 to 6 with a fixed area and gap, and compare each box list with the expected boxes (addendum Tests). Add 1 case with gap 0. Skip the tests when `lua` is not installed. Check: `bats tests/hyprland.bats` passes.
3. Register the layout in `config/hypr/hyprland.lua` and set `general.layout = "equator"`. Add the manifest row and run `bin/auspex check skill --fix`. Check: `bin/auspex check hyprland` passes (or prints skip), and `bin/auspex check keys` passes.

## Operator steps

Do not run `auspex apply` or `hyprctl`. Ticket 08 puts these live tests in the checklist: open 1 to 6 windows on workspace 2 and compare each layout with the addendum rule; SUPER+number and SUPER+SHIFT+number still work; workspace 1 shows the herdr app with no gap.

## CONSTRAINTS

- Warning: do not run `auspex apply`, `hyprctl dispatch`, `systemctl --user` or sudo. No test starts a window.
- Do not change any `hl.window_rule` line, any `hl.workspace_rule` line or any bind.
- No new package. `lua` is already installed.
- Keep all existing bats tests green. Keep `shellcheck` clean.

## DONE WHEN

- `bats tests/hyprland.bats`, `bats tests/keys.bats`, `bin/auspex check hyprland`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own** (plus files that `auspex check skill --fix` generates).

## REPORT

- `horch ledger progress` after steps 2 and 3.
- The `horch ledger done` summary gives the gap result (verify item above) and whether `bin/auspex check hyprland` ran `--verify-config` or printed skip.

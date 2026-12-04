# 03 Workspace 1 is the herdr app only

<!-- horch-ticket: 1 -->
**Persona:** primary `opus`
**Kind:** feature
**Review:** full
**Check:** `bats tests/hyprland.bats`
**Own:** `config/hypr/hyprland.lua`, `bin/auspex-check-hyprland-rules`, `tests/hyprland.bats`
**Do not touch:** `systemd/user/`, `manifest/user.tsv`, `config/hypr/agent-binds.lua`, `config/agent-keys.conf`, `config/herdr-app/`, `themes/`, `system/`, `config/kde/`, `/usr/share/plasma/`, `/etc/sddm.conf.d/`, `~/.config/kdeglobals`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

Workspace 1 shows the herdr app with no gap, border, rounding or shadow. Each other tiled window that opens on or moves to workspace 1 goes to workspace 2.

## CONTEXT

- Spec: `docs/specs/herdr-desktop.md` sections 5.1, 5.2, 5.3, 5.4 and 12.
- Decisions to apply (from `ai_docs/plans/herdr-desktop/decisions.md`):
  - The operator approved the spec on 2026-12-03.
  - The orchestrator applies after merge. Workers do not run `auspex apply`.
- Workspace rule (section 5.1): next to the window rules, add `hl.workspace_rule` for workspace `"1"` with `gaps_in = 0`, `gaps_out = 0`, `border_size = 0`, `no_rounding = true`, `no_shadow = true`, `persistent = true`. Other workspaces keep the theme gaps and borders.
- Window rule (section 5.2): keep the herdr-app rule at line 74 unchanged.
- `window.open` hook (section 5.3): when a window is not class `herdr-app`, is not floating, and opens on workspace 1, move it to workspace 2. Floating windows stay where they open.
- `window.move_to_workspace` hook (section 5.3): the same test, so SUPER+SHIFT+1 on another window moves it back to workspace 2.
- Game rules do not change. A game window that opens tiled on workspace 1 goes to workspace 2. This is intended (section 12).
- **Verify at build** (section 16 item 4): the `HL.Workspace` field that holds the name (`name` or `id`), and whether a Lua dispatcher can move a given window by address. Read the Hyprland Lua stubs on this machine. If a Lua dispatcher can do it, use it in place of `hyprctl dispatch`.
- **Verify at build** (section 16 item 3): the workspace 1 window rule does not pull the view on a restart. Do not test it live. Ticket 08 puts it in the checklist. If the operator finds that it pulls the view, a later task adds `silent`.

## PRIOR WORK

Ticket 02 changed the start and stop hooks, SUPER+Return, SUPER+Q and SUPER+SHIFT+E. The orchestrator adds the 02 summary here.

## STEPS

1. Add the workspace rule. Check: `bin/auspex check hyprland` passes (or prints skip).
2. Add the 2 window hooks. Check: `bin/auspex check hyprland` passes (or prints skip).
3. Extend `bin/auspex-check-hyprland-rules`: FAIL when the workspace 1 rule is missing or lacks `gaps_in = 0`, `gaps_out = 0` or `border_size = 0`, and FAIL when the `window.open` hook is missing. Check: `bin/auspex check hyprland-rules` passes.
4. Add tests to `tests/hyprland.bats` (section 13): the workspace 1 rule sets the 3 values; `check hyprland-rules` prints FAIL when the workspace 1 rule is missing (use a repo copy, as the test at line 199 does). Check: `bats tests/hyprland.bats` passes.

## Operator steps

Do not run `auspex apply` or `hyprctl`. Ticket 08 puts live test 6 of spec section 13 and verify item 3 in the checklist.

## CONSTRAINTS

- Warning: do not run `auspex apply`, `hyprctl dispatch`, `systemctl --user` or sudo. No test starts a window.
- Do not change any `hl.window_rule` line.
- Keep all existing bats tests green. Keep `shellcheck` clean.

## DONE WHEN

- `bats tests/hyprland.bats`, `bin/auspex check hyprland-rules`, `bin/auspex check hyprland`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own** (plus files that `auspex check skill --fix` generates).

## REPORT

- `horch ledger progress` after steps 2 and 4.
- The `horch ledger done` summary names the workspace field and the move method that you used (verify item 4).

# 05 Lua hook on Hyprland config reload

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** feature
**Review:** light
**Check:** `bats tests/heal-lua.bats`
**Own:** `config/hypr/hyprland.lua` (1 hook block only), `tests/heal-lua.bats`
**Do not touch:** `config/hypr/equator.lua`, `config/hypr/agent-binds.lua`, `tests/hyprland.bats`, `lib/`, `bin/`, `hooks/`, `systemd/`, `manifest/`, `claude/`, `agent/`, `system/`, `themes/`, `config/kde/`, `~/.config/`, `~/.local/state/auspex/`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

Each Hyprland config reload, also after a hand edit, runs `auspex heal kick hypr-reload`. The hook stays above the first `dofile`, so a broken `equator.lua` cannot stop it from loading.

Requirement: R4 (Lua hook kicks).

## CONTEXT

- Spec: `docs/specs/self-heal.md` section 5.2. If the spec or `config/hypr/equator.lua` is missing, send BLOCKED.
- Add this block near the top of `config/hypr/hyprland.lua`, before `dofile(config_dir .. "agent-binds.lua")` and before `local equator = dofile(config_dir .. "equator.lua")`:

  ```lua
  -- Self-heal: ask auspex to check the config after each reload, also after a hand edit.
  -- This must stay before the first dofile, so that a failed dofile does not stop it.
  hl.on("config.reloaded", function()
    hl.exec_cmd(os.getenv("HOME") .. "/.local/bin/auspex heal kick hypr-reload")
  end)
  ```

- Put it next to the other `hl.on(...)` blocks at the top (`hyprland.start`, `hyprland.shutdown`), if they are above the first `dofile`. Change no other line.
- `hl.exec_cmd` returns at once, and the kick uses `--no-block`, so a reload never waits.
- `tests/heal-lua.bats` is a new file. It reads `hyprland.lua` as text: the line number of `hl.on("config.reloaded"` is less than the line number of the first `dofile(`, and the block calls `auspex heal kick hypr-reload`. Ticket 11 adds the same check to `bin/auspex-check-heal`.
- **Open question 1** (`config.reloaded` on a failed config): the stubs do not say whether the event fires when the config has an error. This ticket cannot test it; live test L2 does (ticket 12 checklist). Do not add `config.props_refreshed` in this ticket.

## PRIOR WORK

None. This ticket shares no file with the other tickets and can run beside them. The orchestrator adds its summary here.

## STEPS

1. Add the block. Check: `bats tests/hyprland.bats` still passes, and `bin/auspex check hyprland` passes if it does not need a display (else run it with `--no-display` through `bin/auspex check --no-display`).
2. Write `tests/heal-lua.bats`. Check: `bats tests/heal-lua.bats` passes, and it fails when you move the block below the first `dofile` in a temp copy.

## CONSTRAINTS

- Warning: do not run `auspex apply`, `auspex undo`, `hyprctl reload`, `hyprctl dispatch`, `systemctl --user` or sudo. Do not copy `hyprland.lua` to `~/.config/hypr/`.
- No new package. No new resident process. No KDE change.
- Keep all existing bats tests green.

## DONE WHEN

- `bats tests/heal-lua.bats`, `bats tests/hyprland.bats`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after step 2.
- The `horch ledger done` summary says that Open question 1 stays open for live test L2.

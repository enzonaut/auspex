# 04 Keys list from bind labels, and SUPER+/

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** feature
**Review:** full
**Check:** `bats tests/keys.bats`
**Own:** `config/hypr/hyprland.lua`, `config/hypr/keys.txt`, `config/hypr/agent-binds.lua`, `bin/auspex-keys`, `bin/auspex-check-keys`, `manifest/user.tsv`, `tests/keys.bats`, `tests/hyprland.bats`
**Do not touch:** `config/agent-keys.conf`, `config/herdr-app/`, `systemd/user/`, `themes/`, `system/`, `config/kde/`, `/usr/share/plasma/`, `/etc/sddm.conf.d/`, `~/.config/kdeglobals`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

Each Hyprland bind has a `-- key:` label. `auspex keys render` makes `config/hypr/keys.txt` from the labels, `auspex check keys` fails when it is out of date, and SUPER+/ shows the list in fuzzel.

## CONTEXT

- Spec: `docs/specs/herdr-desktop.md` sections 8.1, 8.2, 8.3, 8.5 and 11.
- Decisions to apply (from `ai_docs/plans/herdr-desktop/decisions.md`):
  - The operator approved the spec on 2026-12-03.
  - The orchestrator applies after merge. Workers do not run `auspex apply`.
- Labels (section 8.1): put `-- key: <KEYS> | <TEXT>` on the line before each `hl.bind(` in `config/hypr/hyprland.lua`. The workspace loop has 1 label before the `for` line: `-- key: SUPER + 1..9 | Go to workspace 1 to 9`. The `SHIFT` loop bind needs its own label line in the same way (for example `SUPER + SHIFT + 1..9 | Move window to workspace 1 to 9`); if 1 label cannot cover 2 binds in 1 loop, split the loop into 2 loops. The media and brightness keys share 1 label: `-- key: Media keys | Volume, mute, play, brightness`. Each text uses Simplified Technical English and is at most 40 characters.
- Generator (section 8.2): `bin/auspex-keys` adds `config/hypr/keys.txt` to `MADE`. It reads `hyprland.lua` and the `agent-binds.lua` text that it makes. It also writes the label line into `agent-binds.lua`, for example `-- key: SUPER + ALT + A | Open a Claude agent window`. It fails when an `hl.bind(` line has no label before it, and when a label has no `hl.bind(` or `for` line after it. `keys.txt` has 1 row per line, `<KEYS padded to 22>  <TEXT>`, in file order, and starts with the "Made by auspex keys render. Do not edit." header.
- `config/kde/agent-shortcuts.ini` is also in `MADE`. It must not change. `auspex check kde-untouched` must pass.
- `bin/auspex-check-keys` (section 8.2): change only the FAIL text "differs from config/agent-keys.conf" to "is out of date".
- SUPER+/ (section 8.3): `hl.bind("SUPER + slash", hl.dsp.exec_cmd("pidof fuzzel || fuzzel --dmenu --prompt 'Keys  ' --width 60 --lines 20 < ~/.config/hypr/keys.txt"))` with the label `-- key: SUPER + / | Show all keys`. The selection is not run.
- Manifest (section 11): add 1 row, `copy`, `any`: `config/hypr/keys.txt` to `~/.config/hypr/keys.txt`.
- Do not add `keys-data.js` to `MADE`. Ticket 06 adds it with the herdr app mod.
- **Verify at build** (section 16 item 6): the key name `slash`. Read the xkb keysym names on this machine (`/usr/include/xkbcommon/xkbcommon-keysyms.h` has `XKB_KEY_slash`). Do not run `wev`. Ticket 08 puts the live test in the checklist.

## PRIOR WORK

Ticket 03 added the workspace 1 rule and the window hooks. The orchestrator adds the 03 summary here.

## STEPS

1. Add a label before each bind and the loop and media labels. Add the SUPER+/ bind. Check: `grep -c '^hl.bind(' config/hypr/hyprland.lua` plus the loop binds equals the number of binds that `keys.txt` covers (count by hand and write the numbers in the report).
2. Extend `bin/auspex-keys` and run `bin/auspex keys render`. Check: `bin/auspex check keys` passes, and `git diff --stat config/kde/` is empty.
3. Change the FAIL text in `bin/auspex-check-keys`. Add the manifest row and run `bin/auspex check skill --fix`. Check: `bin/auspex check skill` passes.
4. Write `tests/keys.bats` (section 13): every `hl.bind(` line has a `-- key:` label; `auspex keys render --print` equals the committed `keys.txt`; a repo copy with a bind without a label makes `auspex keys render` fail; a repo copy with a label and no bind fails; a changed label makes `auspex check keys` print "is out of date". Update the test at `tests/hyprland.bats` line 78 if the label line in `agent-binds.lua` breaks it. Check: `bats tests/keys.bats` and `bats tests/hyprland.bats` pass.

## Operator steps

Do not run `auspex apply` or `fuzzel`. Ticket 08 puts live test 8 of spec section 13 in the checklist.

## CONSTRAINTS

- Warning: do not run `auspex apply`, `fuzzel`, `hyprctl dispatch` or sudo.
- Do not change a bind key or a bind action, except to add the SUPER+/ bind and to split a loop. Add only label lines.
- Do not edit `config/hypr/keys.txt` or `config/hypr/agent-binds.lua` by hand. Only `bin/auspex keys render` writes them.
- Keep all existing bats tests green. Keep `shellcheck` clean.

## DONE WHEN

- `bats tests/keys.bats`, `bats tests/hyprland.bats`, `bin/auspex check keys`, `bin/auspex check hyprland`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own** (plus files that `auspex check skill --fix` generates).

## REPORT

- `horch ledger progress` after steps 2 and 4.
- The `horch ledger done` summary gives the number of rows in `keys.txt` and the result of verify item 6 (`slash`).

# 06 Keys view in the herdr app

<!-- horch-ticket: 1 -->
**Persona:** primary `opus`
**Kind:** feature
**Review:** full
**Check:** `bats tests/keys.bats`
**Own:** `config/herdr-app/mods/auspex-keys/mod.json`, `config/herdr-app/mods/auspex-keys/main.js`, `config/herdr-app/mods/auspex-keys/keys-data.js`, `templates/herdr-app/auspex-keys.js.tpl`, `config/herdr-app/layouts/avgvr.json`, `bin/auspex-keys`, `bin/auspex-check-keys`, `manifest/user.tsv`, `tests/keys.bats`
**Do not touch:** `config/hypr/hyprland.lua`, `config/hypr/equator.lua`, `config/hypr/agent-binds.lua`, `config/agent-keys.conf`, `config/herdr-app/mods/avgvr-spaces/`, `config/herdr-app/settings.json`, `systemd/user/`, `themes/`, `system/`, `config/kde/`, `/usr/share/plasma/`, `/etc/sddm.conf.d/`, `~/.config/kdeglobals`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

A herdr app mod `auspex-keys` shows the desktop keys list. The operator opens it from the command palette ("Show desktop keys") and, if a layout can place a mod tab, from a "Keys" tab in the first space. `auspex keys render` makes its data file, and `auspex check keys` fails when the data is out of date.

## CONTEXT

- Spec: `docs/specs/herdr-desktop.md` sections 8.2, 8.4, 11 and 13.
- Decisions to apply (from `ai_docs/plans/herdr-desktop/decisions.md`):
  - The operator approved the spec on 2026-12-03.
  - The orchestrator applies after merge. Workers do not run `auspex apply`.
  - The herdr app is the only terminal.
- `mod.json` (section 8.4): `{ "place": "none", "title": "Keys", "palette": [ { "title": "Show desktop keys", "do": "mod.open auspex-keys" } ] }`.
- `main.js` (section 8.4): imports `KEYS` from `./keys-data.js` and draws a 2-column list (keys, text) with the AVGVR theme tokens, in the same gpui-kit style as `config/herdr-app/mods/avgvr-spaces/main.js`. It adds 3 fixed rows at the top: "<palette key> | Command palette (herdr)", "<help key> | herdr's own keys" and "SUPER + / | This list anywhere". Read the real keys of the `app.palette` and `app.help` commands from the herdr app and write them in place of `<palette key>` and `<help key>`. Do not copy the other herdr app keys.
- Generator (section 8.2): `bin/auspex-keys` adds `config/herdr-app/mods/auspex-keys/keys-data.js` to `MADE`. The file is `export const KEYS = [ ["SUPER + Return", "Go home to herdr"], ... ];`, with the rows of `keys.txt` in the same order, and starts with the "Made by auspex keys render. Do not edit." header (as a JS comment).
- `bin/auspex-check-keys` compares each made file with the `--print` output. With `keys-data.js` in `MADE`, it fails when the data is out of date. Change it only if it needs a change for a `.js` file.
- Layout (section 8.4): add the mod once to `config/herdr-app/layouts/avgvr.json` as a tab named "Keys" in the first space, but only if a layout can place a mod tab.
- Manifest (section 11): add 3 rows, `copy`, `any`, for `mod.json`, `main.js` and `keys-data.js` to `~/.config/herdr-app/mods/auspex-keys/`. Use the column format of the `avgvr-spaces` rows.
- `config/kde/agent-shortcuts.ini` is also in `MADE`. It must not change.
- **Verify at build** (section 16 item 7), and write each result in the report:
  1. The `palette` entry format of `mod.json`. Read `~/.config/herdr-app/AGENTS.md` and run `herdr-app check auspex-keys` if that command reads the repo copy without a running app.
  2. Whether a mod can import a relative file (`./keys-data.js`). If it cannot, the generator writes the whole `main.js` from `templates/herdr-app/auspex-keys.js.tpl`, and `main.js` replaces `keys-data.js` in `MADE` and in the manifest.
  3. Whether a layout can place a mod tab. If it cannot, do not change `avgvr.json`. The palette entry is then the only path in the herdr app, and SUPER+/ still meets the requirement.

## PRIOR WORK

Ticket 04 added the `-- key:` labels, `keys.txt`, the `MADE` entry for `keys.txt` and `tests/keys.bats`. Ticket 05 added the `equator` layout. The orchestrator adds the 04 and 05 summaries here.

## STEPS

1. Do the 3 verify items. Write the results with `horch ledger progress`.
2. Extend `bin/auspex-keys` and run `bin/auspex keys render`. Check: `bin/auspex check keys` passes, and `git diff --stat config/kde/` is empty.
3. Write `mod.json` and `main.js` (or the template). Check: `herdr-app check auspex-keys` passes if verify item 1 found that it works without a running app; else `node --check` on `main.js` if `node` is installed.
4. Add the "Keys" tab to `avgvr.json` if verify item 3 allows it. Check: `jq . config/herdr-app/layouts/avgvr.json` exits 0.
5. Add the manifest rows and run `bin/auspex check skill --fix`. Check: `bin/auspex check skill` passes.
6. Extend `tests/keys.bats` (section 13): `auspex keys render --print` equals the committed `keys-data.js`; `keys-data.js` has the same row count as `keys.txt`; a changed label makes `auspex check keys` fail on `keys-data.js`; `mod.json` has the "Show desktop keys" palette entry. Check: `bats tests/keys.bats` passes.

## Operator steps

Do not run `auspex apply` and do not start or restart the herdr app. Ticket 08 puts live test 9 of spec section 13 in the checklist, and the "Keys" tab test if step 4 added it.

## CONSTRAINTS

- Warning: do not run `auspex apply`, `systemctl --user` or sudo. Do not stop, start or reload the running herdr app. No test starts `herdr-app`.
- Do not edit `keys-data.js` by hand. Only `bin/auspex keys render` writes it.
- Do not change `config/herdr-app/mods/avgvr-spaces/` or any other space in `avgvr.json`.
- No new package.
- Keep all existing bats tests green. Keep `shellcheck` clean.

## DONE WHEN

- `bats tests/keys.bats`, `bats tests/hyprland.bats`, `bin/auspex check keys`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own** (plus files that `auspex check skill --fix` generates).

## REPORT

- `horch ledger progress` after steps 1, 2 and 6.
- The `horch ledger done` summary gives the 3 verify results (palette format, relative import, mod tab) and the 2 herdr keys that the fixed rows show.

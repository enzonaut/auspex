# 07 SDDM preselects the Hyprland session

<!-- horch-ticket: 1 -->
**Persona:** primary `opus`
**Kind:** feature
**Review:** full
**Check:** `bats tests/theme-build.bats`
**Own:** `themes/avgvr/sddm/Main.qml`, `tests/theme-build.bats`, `system/files/avgvr/sddm/Main.qml` (only by `bin/auspex theme build`), `system/files/avgvr/SHA256SUMS` (only by `bin/auspex theme build`), `themes/avgvr/generated/INPUTS.sha256` (only by `bin/auspex theme build`)
**Do not touch:** `system/steps/`, `/etc/sddm.conf.d/`, `/var/lib/sddm/`, `/usr/share/sddm/`, `templates/sddm/`, `config/hypr/`, `config/herdr-app/`, `manifest/user.tsv`, `config/kde/`, `/usr/share/plasma/`, `~/.config/kdeglobals`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

The AVGVR SDDM theme preselects `hyprland.desktop` at each login. Plasma stays in the list, and the operator can select it for 1 login.

## CONTEXT

- Spec: `docs/specs/herdr-desktop.md` sections 9.1, 9.2, 9.3, 12, 13 and 14.
- Decisions to apply (from `ai_docs/plans/herdr-desktop/decisions.md`):
  - The operator approved the spec on 2026-12-03.
  - No auto-login. The operator rejected it.
  - Do not use `hyprland-uwsm.desktop`. uwsm is not installed.
- The source is `themes/avgvr/sddm/Main.qml`. Only `bin/auspex theme build` writes `system/files/avgvr/` and `SHA256SUMS`. Do not edit a file under `system/files/avgvr/` by hand.
- Change (section 9.3):
  - Line 13 `property int sessionIndex: sessionModel.lastIndex` becomes `property int sessionIndex: defaultSession()`, with the function `defaultSession()` of section 9.3. It returns the index of the session whose `file` contains `hyprland.desktop`, else `sessionModel.lastIndex`.
  - The `Repeater` over `sessionModel` (lines 45 to 52) gets `property string file: model.file` on its delegate, next to the name.
  - If `defaultSession()` runs before the `Repeater` has made its items, it can return the fallback. Make sure that the selected index is correct after the `Repeater` completes (for example, set `sessionIndex` again in the delegate `Component.onCompleted` when its file is `hyprland.desktop`). Write the method in the report.
- Clock: keep the clock format "h:mm AP". Another task changes the 2 clock lines (lines 310 and 315 show "HH:mm" on this base). Do not change the clock lines. If your base still shows "HH:mm" at the start, send a QUESTION to the orchestrator before you edit, because the 2 tasks then edit the same file.
- **Verify at build** (section 16 item 8): that `model.file` holds the session file name. SDDM 0.21 has the roles `file`, `name`, `exec` and `comment`. You can run `sddm-greeter-qt6 --test-mode --theme <dir>` only if it does not need sudo and does not touch the running SDDM. Else put it in the operator steps.

## PRIOR WORK

None. This ticket shares no file with tickets 01 to 06.

## STEPS

1. Change `themes/avgvr/sddm/Main.qml`. Check: `grep -c 'hyprland.desktop' themes/avgvr/sddm/Main.qml` is 1 or more, and `grep -c 'property string file: model.file' themes/avgvr/sddm/Main.qml` is 1.
2. Run `bin/auspex theme build`. Check: `bin/auspex check theme` passes, and `git diff --name-only` shows only `Main.qml` (2 copies), `SHA256SUMS` and `INPUTS.sha256` (and no font or image).
3. Add tests to `tests/theme-build.bats` (section 13): `Main.qml` searches for `hyprland.desktop` and falls back to `sessionModel.lastIndex`; the delegate has `property string file: model.file`; `system/files/avgvr/sddm/Main.qml` equals `themes/avgvr/sddm/Main.qml`. Check: `bats tests/theme-build.bats` passes.

## Operator steps

Warning: run sudo only at a TTY or in the pane that `auspex system prepare` opens.

1. `sddm-greeter-qt6 --test-mode --theme /home/<user>/repos/auspex/system/files/avgvr/sddm` (if the worker did not run it). Hyprland is preselected. Escape closes it.
2. `sudo auspex system apply 060`. Step 060 does not change.
3. Log out. SDDM shows Hyprland preselected. Select Plasma for 1 login; at the next login Hyprland is preselected again.

Ticket 08 puts live tests 1 and 10 of spec section 13 in the checklist.

## CONSTRAINTS

- Warning: do not run `auspex system apply`, `auspex apply`, `systemctl` or sudo. Do not restart SDDM.
- Do not change the clock lines, the session control (`stepSession()`) or any other part of the theme.
- Do not edit a file under `system/files/avgvr/` by hand.
- Keep all existing bats tests green. Keep `shellcheck` clean.

## DONE WHEN

- `bats tests/theme-build.bats`, `bin/auspex check theme`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own** (plus files that `auspex check skill --fix` generates).

## REPORT

- `horch ledger progress` after steps 2 and 3.
- The `horch ledger done` summary gives the result of verify item 8, the method that keeps the index correct after the `Repeater` completes, and whether the test-mode greeter ran.

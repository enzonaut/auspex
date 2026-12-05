# The lock screen shows the password field, the user name and the clock

<!-- horch-ticket: 1 -->
**Persona:** primary `opus`
**Kind:** quality
**Review:** none
**Check:** `bats tests/render.bats && bin/auspex check --no-display`
**Own:** `templates/hypr/hyprlock.conf.tpl`, `tests/render.bats`, `ai_docs/plans/lock-band-visible/`, `ai_docs/plans/lock-unlock-fix/diagnosis.md`, `docs/checklists/lock-screen.md`
**Do not touch:** `config/hypr/hyprland.lua`, `tests/hyprland.bats`, `themes/avgvr/sddm/`, `/etc/`, `system/`

The operator was locked out a 2nd time on 2026-12-04 at 18:38. Operator words: "Bro it's locked and I can't log back in. There's no way for me to login."

Goal: the lock screen shows each widget of the band, and a screenshot proves it.

## Facts (the orchestrator read these on 2026-12-04)

- The operator photo of the live lock screen is `ai_docs/plans/lock-band-visible/operator-photo.jpg`. Read it first.
- The photo shows these widgets: the backdrop, the mark, "AVSPEX", "LEG · XIV · AVGVR", the host label, the 2 rail images, the dark band.
- The photo does not show these widgets: "OPERATOR", the user name, the user underline, the password field, "PASSWORD", the gold underline, the clock. All of them are inside the band.
- So each label and the input-field that sits over a `shape` is not visible. Each widget with no `shape` under it is visible.
- Probable cause, not verified: hyprlock 0.9.7 draws the band `shape` widgets above the labels and the input-field. The template sets no `zindex`.
- The live config at that time was the template of main (before commit fc8ce62). The run branch `fleet/parked-worktrees-2` has fc8ce62 (T-2): `ignore_empty_input`, `check_text`, `fail_text`, the placeholder. Your worktree has it. T-2 did not verify the look: its `grim` capture failed.
- T-2 cause analysis is `ai_docs/plans/lock-unlock-fix/diagnosis.md`. It stays valid. It missed this fault.
- The monitor is DP-2, 5120x2160, scale 1. hyprlock is 0.9.7-2. Hyprland is 0.57.2-1.

## Do

1. Read the hyprlock 0.9.7 source for the draw order of widgets (`zindex`, the default per widget type, the sort). State the rule in `ai_docs/plans/lock-band-visible/diagnosis.md`.
2. Fix `templates/hypr/hyprlock.conf.tpl` so that each band widget draws above the band shapes. Set an explicit `zindex` on each widget. Do not depend on a default.
3. Add a test in `tests/render.bats`: each `shape` and rail `image` has a lower `zindex` than each `label` and the `input-field`.
4. WARNING: do not start hyprlock in the operator session. Verify in a nested Hyprland only. T-2 found that a nested window on a hidden workspace gets no frames, and that `HYPRLAND_HEADLESS_ONLY=1` fails. So open the nested Hyprland window on the active workspace of the operator. Keep it open for at most 60 s. Start it with `timeout 90` so that it always ends.
5. Render the template to a temp file (see how `tests/render.bats` renders it). Run `hyprlock -c <file>` with the `WAYLAND_DISPLAY` of the nested instance. Capture it with `grim` from the host on the region of the nested window. Save the PNG to `ai_docs/plans/lock-band-visible/nested-lock.png`. Read the PNG. Confirm that each of the 7 missing widgets is visible.
6. Stop the nested hyprlock with `kill -USR1 <pid>`. Use the PID. Do not use pkill or killall.
7. WARNING: send no password to the real PAM service. 3 failures lock the operator account for 600 s.
8. If the capture fails again, state "look not verified" and give the exact reason. Do not report the look as verified without a PNG that you read.
9. Add a section "2nd lockout" to `ai_docs/plans/lock-unlock-fix/diagnosis.md` with the cause and the fix.
10. Add a live-test checklist `docs/checklists/lock-screen.md` for the operator. Step 1 of it arms a safety unlock before the test: `systemd-run --user --on-active=90 sh -c 'kill -USR1 $(pidof hyprlock)'`. Then: lock with SUPER + Escape, check that each band widget is visible, type the password, press Enter 1 time.
11. Do not run `auspex apply`. The orchestrator applies after the merge.

## Done when

- The Check line passes.
- `nested-lock.png` shows the password field, the user name and the clock, or the DONE report states "look not verified" with the reason.
- The DONE report states: the draw-order rule, each changed line, and what is not verified.

## Out of scope

- faillock settings.
- A new layout or new colors.

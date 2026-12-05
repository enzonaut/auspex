# Lock screen band widgets not visible: diagnosis

Ticket: `ai_docs/plans/lock-band-visible/ticket.md` (T-10).
Version: hyprlock 0.9.7. Source read: `src/config/ConfigManager.cpp`,
`src/renderer/Renderer.cpp` (tag v0.9.7).

## Symptom

`operator-photo.jpg`, 2026-12-04. The backdrop, mark, AVSPEX, LEG · XIV · AVGVR,
host label, 2 rails and the dark band show. 7 widgets inside the band do not
show: OPERATOR, the user name, the user underline, the password field,
PASSWORD, the gold underline and the clock.

## Draw-order rule (hyprlock 0.9.7)

1. `CConfigManager::getWidgetConfigs` collects the widgets by type, in this
   order: background, shape, image, input-field, label.
2. `CRenderer::getOrCreateWidgetsFor` (Renderer.cpp:394-398) sorts that list
   with `std::ranges::sort` by `zindex`, and draws it from first to last. A
   higher zindex draws later, so it is on top.
3. `std::ranges::sort` is not stable. Widgets with the same zindex can draw
   in any order. The file order and the type order do not decide it.
4. Default zindex (ConfigManager.cpp:272, 289, 306, 341, 355): background -1,
   shape 0, image 0, input-field 0, label 0.

## Cause

The template set no zindex. So every widget except the background had
zindex 0, and the unstable sort put the band shape (full width, 174 px,
`bg_darker`) above the labels and the input-field. The band covered the 7
widgets inside it. The widgets outside the band (mark, AVSPEX, LEG, host)
have nothing above them, so they showed.

## Fix (templates/hypr/hyprlock.conf.tpl)

Each widget sets its own zindex:

| zindex | Widgets |
|---|---|
| -1 | backdrop (background) |
| 0 | band (100% x 174 shape) |
| 1 | 4 band trims, user underline, mark, 2 rail images |
| 2 | input-field |
| 3 | gold underline (it lies in the bottom 5 px of the input-field: y 1626 to 1631, field y 1511 to 1631) |
| 4 | all 8 labels (PASSWORD lies inside the input-field box) |

The test "hyprlock draws the band shapes and rails below the labels and the
input-field" in `tests/render.bats` checks that each widget has a zindex,
that each shape and image except the gold underline is below the input-field
and each label, and that the gold underline is above the input-field and
below each label.

## Nested test (2026-12-04 18:49)

1. Rendered the template with `themes/avgvr/colors.toml`.
2. Started `timeout 90 Hyprland -c nested.lua` on the operator's active
   workspace. Focused the nested window with
   `hl.dsp.focus({ window = "class:aquamarine" })` and made it fullscreen
   (5120x2160).
3. Started `hyprlock -c <file>` with `WAYLAND_DISPLAY=wayland-2`.
4. Captured `nested-lock.png` with `grim -g "0,0 5120x2160"` from the host.
5. Stopped hyprlock with `kill -USR1 <pid>` (PID 445429), then stopped the
   nested Hyprland with its PID.

Result: `nested-lock.png` shows the 7 band widgets on top of the band:
OPERATOR, the user name, the user underline, the password field, PASSWORD,
the gold underline and the clock.

Not verified: the real monitor in the operator session (the nested test did
not use `auspex apply`). The banner "Hyprland was started without
start-hyprland" in the PNG comes from the nested Hyprland, not from hyprlock.

## A USR1 stop adds 1 faillock failure

`kill -USR1` stops hyprlock while its PAM conversation waits for a password.
PAM logs a failure, and faillock counts it:

```
18:46:33 hyprlock[...]: pam_unix(hyprlock:auth): conversation failed
18:46:33 hyprlock[...]: pam_unix(hyprlock:auth): auth could not identify password for [lordvader]
18:49:58 hyprlock[445429]: pam_unix(hyprlock:auth): conversation failed
18:49:58 hyprlock[445429]: pam_unix(hyprlock:auth): auth could not identify password for [lordvader]
```

So after each USR1 stop, run `faillock --user $USER --reset` (no sudo
needed) and confirm with `faillock --user $USER` that the tally is empty.

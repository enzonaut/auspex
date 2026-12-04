# herdr desktop acceptance checklist

This checklist only observes. Do not change a config to make an item pass.

The operator runs this list after the orchestrator applies the merged work. Spec: `docs/specs/herdr-desktop.md` sections 13 and 16. Layout rule: `ai_docs/plans/herdr-desktop/layout-addendum.md`.

Write `pass`, `fail`, or `skip` in the Result column. Write a note when the result is not `pass`.

## Part 1: System step

WARNING: Run each sudo command only at a TTY or in the pane that `auspex system prepare` opens.

| # | Item | Result | Notes |
|---|---|---|---|
| 1 | Run `sudo auspex system apply 060`. The command exits with 0. | | |
| 2 | Run `sddm-greeter-qt6 --test-mode --theme ~/repos/auspex/system/files/avgvr/sddm`. The greeter shows Hyprland preselected. Push Escape to close it. | | |

## Part 2: Live tests (spec section 13)

Run these items in a Hyprland session, except where an item names Plasma.

| # | Item | Result | Notes |
|---|---|---|---|
| 3 | Run `auspex apply`. Log out and log in. SDDM shows Hyprland preselected. | | |
| 4 | The wallpaper and the "Starting herdr" notification show. Then the herdr app fills workspace 1 with no gap and no border. | | |
| 5 | Push SUPER+Q on the herdr app. The hint shows. The app stays. | | |
| 6 | Quit the herdr app from inside it. It comes back in about 1 s with the same spaces. | | |
| 7 | Run `kill -SEGV` on the herdr app main process. The app comes back. `journalctl --user -u herdr-desktop` shows the crash. | | |
| 8 | On workspace 1, open an app from SUPER+Space. The app opens on workspace 1 and tiles next to the herdr app. Workspace 1 now has the normal gaps and borders. Close the app. Workspace 1 again has no gap and no border. | | |
| 9 | From workspace 2, push SUPER+Return. The view goes to the herdr app. | | |
| 10 | Push SUPER+/. The keys list shows. Push Escape. The list closes. | | |
| 11 | In the herdr app palette, select "Show desktop keys". The same list shows. | | |
| 12 | Select Plasma at SDDM. Plasma starts. `systemctl --user is-active herdr-desktop` prints `inactive`. At the next login, Hyprland is preselected. | | |
| 13 | Push SUPER+SHIFT+E. Hyprland exits. `herdr-desktop` is `inactive`. | | |
| 14 | In a Plasma session, run `systemctl --user start herdr-desktop.service`. See the steps below. | | |

## Part 3: The equator layout

| # | Item | Result | Notes |
|---|---|---|---|
| 15 | On workspace 2, open 1 to 6 windows. Compare each count with the rule below. | | |
| 16 | SUPER+number goes to each workspace. SUPER+SHIFT+number moves the window to that workspace. | | |
| 17 | Workspace 1 with only the herdr app shows no gap. | | |
| 17a | With 2 or more windows, push SUPER+Arrows and SUPER+H/J/K/L. Focus moves in that direction. | | |
| 17b | Push SUPER+SHIFT+Arrows and SUPER+SHIFT+H/J/K/L. The window swaps with its neighbor in that direction. | | |
| 17c | Hold SUPER and drag with the left mouse button. The window moves. Drag with the right mouse button. The window resizes. | | |
| 17d | Push SUPER+Escape. The lock screen shows. SUPER+L does not lock. | | |

## Part 4: The herdr app Keys view

| # | Item | Result | Notes |
|---|---|---|---|
| 18 | The herdr app Keys view shows the same keys as SUPER+/. | | |

## Part 5: Operator verify items (spec section 16)

| # | Item | Result | Notes |
|---|---|---|---|
| 19 | Run `herdr-app ls`. Run `systemctl --user restart herdr-desktop`. Run `herdr-app ls` again. Both lists show the same spaces. (16.2) | | |
| 20 | Restart Hyprland while workspace 2 shows. The workspace 1 window rule does not pull the view to workspace 1. (16.3) | | |
| 21 | SUPER+/ works. This confirms the key name `slash`. (16.6) | | |

## Item 14: unit start in Plasma

1. Log in to Plasma.
2. Run `systemctl --user start herdr-desktop.service`.
3. Run `systemctl --user status herdr-desktop.service`. Expect: the `ExecCondition` skips the unit, and the unit is `inactive`.
4. Wait 10 s. Run the status command again. Expect: the unit is still `inactive`. The journal shows no restart loop.

Item 14 verifies spec section 16 item 1. Ticket 01 did not verify it.

## Item 15: equator rule

| Windows | Expected tiles |
|---|---|
| 1 | The window fills the work area. |
| 2 | 2 columns, side by side. |
| 3 | Top-left, top-right, bottom full width. |
| 4 | The 4 corners. |
| 5 | 3 on top, 2 on the bottom. |
| 6 | 3 on top, 3 on the bottom. |

Windows fill the top row left to right, then the bottom row left to right. Write each count that fails in the Notes column.

## Undo path

If the session does not work, use a TTY.

1. `auspex undo` reverts the user tier.
2. WARNING: run this sudo command only at a TTY. `sudo auspex system undo` reverts the system steps.

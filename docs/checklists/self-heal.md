# Self-heal live-test checklist

This checklist only observes. Do not change a config to make an item pass, except where an item tells you to add a test error.

The operator runs this list after the orchestrator applies the merged work. Spec: `docs/specs/self-heal.md` sections 12, 13, 14 and 17.2, and Open questions 1, 8 and 10.

Write `pass`, `fail`, or `skip` in the Result column. Write a note when the result is not `pass`.

## Part 1: Timer and state

| # | Item | Result | Notes |
|---|---|---|---|
| L1 | Run `auspex apply`. `systemctl --user list-timers auspex-heal.timer` shows the timer. `auspex heal status` shows `on`. | | |

## Part 2: Faults in Hyprland

WARNING: L2 breaks the desktop on purpose. Run it in a herdr pane that stays open. Write down the generation number from `auspex status` first.

| # | Item | Result | Notes |
|---|---|---|---|
| L2 | Add a syntax error to `config/hypr/equator.lua` in the repo. Commit. Run `auspex apply`. Wait. The agent fixes the file and commits `heal <fault id>`. The agent applies. The error banner goes away. 1 notification shows. `auspex heal log` shows the fault. Then run `auspex undo` and `git revert` the test commits. Record Open question 1 in the Records table. | | |
| L3 | From a herdr pane, rename `~/.config/hypr/equator.lua` away and back. The reload remedy fixes the fault with no agent call. `auspex heal log` shows this. | | |

WARNING: L4 breaks the desktop on purpose. Run it in a herdr pane that stays open. Write down the generation number from `auspex status` first.

| # | Item | Result | Notes |
|---|---|---|---|
| L4 | Run `systemctl --user kill --signal=KILL herdr-desktop.service` 6 times in 60 s. `auspex-heal-kick@herdr-desktop.service.service` runs. The restart remedy brings the herdr app back. | | |

## Part 3: Plasma and the off switch

| # | Item | Result | Notes |
|---|---|---|---|
| L5 | Log in to KDE Plasma. Wait for the timer. No heal notification shows. `heal.log` has 1 "not Hyprland" line. `auspex check kde-untouched` passes. | | |
| L6 | Run `auspex heal off --reason test`. Repeat the L2 error. No heal run starts. Run `auspex heal on`. Fix the error by hand. | | |

## Records

| Open question | What to record | Answer |
|---|---|---|
| 1 | From L2: did `config.reloaded` fire on the error config (yes or no)? What started the heal run? | |
| 8 | From `heal.log`: did the timer and the Lua hook together cause more than 1 reload for 1 fault id (yes or no)? | |
| 10 | From `heal.log`: is there a stale-instance line (yes or no)? Copy the line. | |

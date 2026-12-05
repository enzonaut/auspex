# Lock screen live-test checklist

The operator runs this list after the orchestrator applies the merged work (T-10, `ai_docs/plans/lock-band-visible/`). Before that, the live `~/.config/hypr/hyprlock.conf` has no zindex and no T-2 fix.

Write `pass`, `fail`, or `skip` in the Result column. Write a note when the result is not `pass`.

WARNING: 3 failed passwords lock the account for 600 s. An empty Enter and a `kill -USR1` stop each count as 1 failure. Type the password 1 time only.

## Part 1: Safety unlock

| # | Item | Result | Notes |
|---|---|---|---|
| L1 | In a terminal, arm the safety unlock: `systemd-run --user --on-active=90 sh -c 'kill -USR1 $(pidof hyprlock); faillock --user $USER --reset'`. It stops hyprlock after 90 s and clears the failure from that stop. Start L2 at once. | | |

## Part 2: Lock and look

| # | Item | Result | Notes |
|---|---|---|---|
| L2 | Lock with SUPER + Escape. | | |
| L3 | OPERATOR shows above the user name, on the left of the band. | | |
| L4 | The user name shows. | | |
| L5 | The user underline shows below the user name. | | |
| L6 | The password field shows, with "TYPE PASSWORD · ENTER". | | |
| L7 | PASSWORD shows at the right end of the password field. | | |
| L8 | The gold underline shows at the bottom of the password field. | | |
| L9 | The clock shows on the right of the band, in 12-hour time. | | |

## Part 3: Unlock

| # | Item | Result | Notes |
|---|---|---|---|
| L10 | Type the password. Press Enter 1 time. "CHECKING · WAIT" shows, then the desktop. | | |
| L11 | Run `faillock --user $USER`. The tally is empty. If not, run `faillock --user $USER --reset`. | | |

If L10 fails, do not type again. Wait for the safety unlock from L1.
